import Foundation

/// Reads Copilot's own session metadata from `~/.copilot/session-state`.
///
/// Hooks remain the source of truth for activity; this only adds what hooks do not carry: the
/// session's display name and whether a turn finally failed after its retries.
enum CopilotSessionNames {
    static var root: URL {
        if let override = ProcessInfo.processInfo.environment["ISLAND_COPILOT_STATE_DIR"] {
            return URL(fileURLWithPath: override)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".copilot/session-state")
    }

    private static let lock = NSLock()
    private static var cache: [String: (name: String?, at: Date)] = [:]
    private static let cacheLifetime: TimeInterval = 5

    /// The session's display name (Copilot titles its terminal "<name> - GitHub Copilot").
    /// Rows found only through process discovery have no hook session ID; for those, use the
    /// session the process holds open most recently. Cached briefly: the poll loop asks often.
    static func name(sessionID: String, copilotPID: Int32, excluding: Set<String> = []) -> String? {
        let key = "\(sessionID)#\(copilotPID)#\(excluding.sorted().joined(separator: ","))"
        lock.lock()
        if let hit = cache[key], Date().timeIntervalSince(hit.at) < cacheLifetime {
            lock.unlock()
            return hit.name
        }
        lock.unlock()

        let name = directory(sessionID: sessionID, copilotPID: copilotPID, excluding: excluding)
            .flatMap(name(in:))
        lock.lock()
        cache[key] = (name, Date())
        lock.unlock()
        return name
    }

    static func directory(sessionID: String, copilotPID: Int32, excluding: Set<String> = []) -> URL? {
        if !sessionID.hasPrefix("process-") {
            let direct = root.appendingPathComponent(sessionID)
            if FileManager.default.fileExists(atPath: direct.path) { return direct }
        }
        return newestSessionDirectory(heldBy: copilotPID, excluding: excluding)
    }

    private static func name(in directory: URL) -> String? {
        guard let text = try? String(contentsOf: directory.appendingPathComponent("workspace.yaml"),
                                     encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") where line.hasPrefix("name:") {
            var value = line.dropFirst("name:".count).trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, first == "\"" || first == "'", value.last == first {
                value = String(value.dropFirst().dropLast())
            }
            return value.isEmpty ? nil : value
        }
        return nil
    }

    private static func newestSessionDirectory(heldBy pid: Int32, excluding: Set<String>) -> URL? {
        guard pid > 0, let directories = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil) else { return nil }
        let lockName = "inuse.\(pid).lock"
        func modified(_ url: URL) -> Date {
            let events = url.appendingPathComponent("events.jsonl")
            return (try? events.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
        }
        return directories
            .filter { !excluding.contains($0.lastPathComponent) }
            .filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent(lockName).path) }
            .max { modified($0) < modified($1) }
    }
}

/// The most recent event types in a session's `events.jsonl`, newest first. Only the file's tail
/// is read, and the result is cached until the file grows: the poll loop asks several times a second.
enum CopilotEventLog {
    private static let lock = NSLock()
    private static var cache: [String: (size: UInt64, types: [String])] = [:]
    private static let tailBytes: UInt64 = 64 * 1024

    static func recentTypes(sessionID: String, copilotPID: Int32) -> [String] {
        guard let directory = CopilotSessionNames.directory(sessionID: sessionID, copilotPID: copilotPID)
        else { return [] }
        let url = directory.appendingPathComponent("events.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return [] }

        lock.lock()
        if let hit = cache[url.path], hit.size == size {
            lock.unlock()
            return hit.types
        }
        lock.unlock()

        try? handle.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        let data = (try? handle.readToEnd()) ?? Data()
        let types = data.split(separator: UInt8(ascii: "\n")).reversed().compactMap { line in
            (try? JSONSerialization.jsonObject(with: line) as? [String: Any])?["type"] as? String
        }

        lock.lock()
        if cache.count > 64 { cache.removeAll() }
        cache[url.path] = (size, types)
        lock.unlock()
        return types
    }
}

/// Detects a turn that Copilot abandoned after exhausting its retries.
///
/// Every failed model call fires `errorOccurred` with `recoverable: true` — including the last
/// one, after which Copilot gives up ("Execution failed … retried 5 times") without an
/// `agentStop`. Only its event log tells the two apart, via a trailing `session.error`.
enum CopilotTurnFailure {
    /// Events that prove the session moved on after an error (a retry, a new turn, a tool).
    private static let progress: Set<String> = [
        "assistant.turn_start", "assistant.message", "model.turn_retry", "model.model_call_started",
        "model.model_call_success", "tool.execution_start", "user.message",
    ]

    static func failed(sessionID: String, copilotPID: Int32) -> Bool {
        for type in CopilotEventLog.recentTypes(sessionID: sessionID, copilotPID: copilotPID) {
            if type == "session.error" { return true }
            if progress.contains(type) { return false }
        }
        return false
    }
}

/// Detects a permission prompt the user already answered. Copilot fires a `notification` hook when
/// it asks, but none when the user approves; the approved tool then runs, often for minutes, before
/// its `postToolUse` arrives. The event log records the answer as `permission.completed`.
enum CopilotPermissionAnswer {
    static func answered(sessionID: String, copilotPID: Int32) -> Bool {
        for type in CopilotEventLog.recentTypes(sessionID: sessionID, copilotPID: copilotPID) {
            if type == "permission.completed" { return true }
            if type == "permission.requested" { return false }
        }
        return false
    }
}
