import Darwin
import Foundation

/// Live child processes of a Copilot CLI process — its foreground and background shells.
///
/// Copilot sends no hook while it waits on a background shell, so these are the only proof that
/// a long-quiet turn is still alive (and, for `crit`, that it is waiting on the user).
enum ChildProcesses {
    private static let lock = NSLock()
    private static var cache: [Int32: (commands: [String], at: Date)] = [:]
    private static let cacheLifetime: TimeInterval = 2

    /// Command lines of the direct children, cached briefly for the poll loop.
    static func commands(of pid: Int32) -> [String] {
        guard pid > 0 else { return [] }
        lock.lock()
        if let hit = cache[pid], Date().timeIntervalSince(hit.at) < cacheLifetime {
            lock.unlock()
            return hit.commands
        }
        lock.unlock()

        var children = [pid_t](repeating: 0, count: 256)
        let bytes = proc_listchildpids(pid, &children, Int32(children.count * MemoryLayout<pid_t>.stride))
        let count = max(0, Int(bytes))   // returns a count of pids on current macOS
        let commands = children.prefix(min(count, children.count)).filter { $0 > 0 }.compactMap(commandLine(of:))

        lock.lock()
        if cache.count > 128 { cache.removeAll() }
        cache[pid] = (commands, Date())
        lock.unlock()
        return commands
    }

    /// argv joined with spaces, read with KERN_PROCARGS2.
    private static func commandLine(of pid: pid_t) -> String? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        var index = MemoryLayout<Int32>.size
        while index < size, buffer[index] != 0 { index += 1 }   // executable path
        while index < size, buffer[index] == 0 { index += 1 }   // padding
        var args: [String] = []
        while index < size, args.count < Int(argc) {
            let start = index
            while index < size, buffer[index] != 0 { index += 1 }
            args.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return args.isEmpty ? nil : args.joined(separator: " ")
    }
}
