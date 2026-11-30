import AppKit
import SwiftUI
import IslandCore

/// Ties everything together: polls the session files, drives the island model, shows the menu,
/// and self-quits when nothing is running so there's no idle process to manage.
@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private lazy var windowController = NotchWindowController(model: model)
    private var pollTimer: Timer?

    private let launchedAt = Date()
    private var notNeededSince: Date?
    private let launchGrace: TimeInterval = 5   // settle time before we may quit
    private let idleQuitDelay: TimeInterval = 4 // "nothing running" must persist this long

    func applicationDidFinishLaunching(_ notification: Notification) {
        Island.ensureDirs()

        // Single instance: if another live app already owns the notch (for example the demo
        // binary alongside the installed app), bow out instead of drawing a second island.
        if let s = try? String(contentsOf: Island.appPidFile, encoding: .utf8),
           let pid = Int32(s.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0,
           pid != ProcessInfo.processInfo.processIdentifier,
           kill(pid, 0) == 0,
           let other = NSRunningApplication(processIdentifier: pid),
           other.executableURL?.lastPathComponent == Island.executableName {
            NSApp.terminate(nil)
            return
        }
        try? "\(ProcessInfo.processInfo.processIdentifier)"
            .write(to: Island.appPidFile, atomically: true, encoding: .utf8)

        // Wire up hooks on first launch / version change, off the main thread.
        // ISLAND_NO_INSTALL=1 skips this for development and screenshots.
        if ProcessInfo.processInfo.environment["ISLAND_NO_INSTALL"] != "1" {
            DispatchQueue.global(qos: .utility).async {
                _ = HookInstaller.ensureInstalledIfNeeded()
            }
        }

        model.onActivate = { [weak self] in self?.toggleExpanded() }
        model.onSelectSession = { [weak self] id in self?.selectSession(id) }
        model.onQuit = { [weak self] in self?.quit() }
        model.onChooseDisplay = { [weak self] id in self?.chooseDisplay(id) }
        windowController.install()

        // Demo/dev: force the expanded presentation so every state can be captured.
        if ProcessInfo.processInfo.environment["ISLAND_FORCE_EXPAND"] == "1" {
            model.userExpanded = true
        }

        let focusTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshFocusedSession() }
        }
        RunLoop.main.add(focusTimer, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshFocusedSession() }
        }

        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
        tick()
    }

    // MARK: current window

    private var focusInFlight = false
    private let focusQueue = DispatchQueue(label: "com.pookify.copilot.focus", qos: .utility)

    /// Mark the session whose terminal is frontmost. Off the main thread: Ghostty is asked for its
    /// front tab over Apple Events.
    private func refreshFocusedSession() {
        guard model.isVisible, model.isMulti, !focusInFlight,
              let front = NSWorkspace.shared.frontmostApplication else {
            if !model.isMulti, model.focusedSessionID != nil { model.focusedSessionID = nil }
            return
        }
        focusInFlight = true
        let sessions = model.sessions
        let pid = front.processIdentifier
        let bundleID = front.bundleIdentifier
        focusQueue.async { [weak self] in
            let id = FocusedSession.identify(frontPID: pid, frontBundleID: bundleID, sessions: sessions)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.focusInFlight = false
                    if self.model.focusedSessionID != id {
                        Log.info("Pookify Copilot: current window session is \(id ?? "none").")
                        self.model.focusedSessionID = id
                    }
                }
            }
        }
    }

    // MARK: poll loop

    private var pollInFlight = false

    private func tick() {
        // Skip if the previous poll's disk work hasn't finished, so slow I/O can't pile up.
        guard !pollInFlight else { return }
        pollInFlight = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            // Directory listing + JSON decode + reaping happen off the main thread so the UI
            // (and the menu-bar passthrough) never stalls on disk.
            let decision = SessionAggregator.evaluate()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.pollInFlight = false
                    self.apply(decision)
                    self.checkLifecycle(liveCount: decision.liveCount)
                }
            }
        }
    }

    /// Push a decision into the model, only touching properties that actually changed so SwiftUI
    /// doesn't re-render 2-3 times a second for nothing.
    private var hidePending = false
    private var hideWork: DispatchWorkItem?
    private var openingWork: DispatchWorkItem?
    private var lastDecision: IslandDecision?

    /// A row click only focuses the terminal that owns the session. The closed bar continues to
    /// follow urgency, so opening a completed session cannot leave the whole island showing Done.
    private func selectSession(_ id: String) {
        guard let session = lastDecision?.sessions.first(where: { $0.id == id }) else {
            Log.info("Pookify Copilot: selected session \(id) is no longer available.")
            NSSound.beep()
            return
        }
        Log.info("Pookify Copilot: opening terminal for session \(id), PID \(session.pid).")
        TerminalActivator.activate(sessionPID: session.pid, sessionID: session.id)
    }

    private func apply(_ d: IslandDecision) {
        lastDecision = d
        let wasVisible = model.isVisible

        if d.visible {
            hidePending = false
            hideWork?.cancel(); hideWork = nil   // a session reappeared mid-collapse: cancel the hide
            if model.collapsing { model.collapsing = false }
            if !model.isVisible {
                model.isVisible = true
                // Never emerge in the expanded presentation: slide out as the slim bar first,
                // then expand downward once the reveal has settled (mirror of the hide path).
                model.opening = true
                openingWork?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.model.opening = false
                        self.openingWork = nil
                    }
                }
                openingWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
            }
            // The scalar fields describe the most urgent session; the list feeds the expanded
            // stack. The window's interactive zone depends on the session count.
            let shown = d.sessions[0]   // d.visible implies sessions is non-empty
            if model.sessions != d.sessions {
                let countChanged = model.sessions.count != d.sessions.count
                model.sessions = d.sessions
                if countChanged { windowController.refreshInteractivity() }
            }
            if model.displayedId != shown.id { model.displayedId = shown.id }
            if model.provider != shown.provider { model.provider = shown.provider }
            if model.state != shown.state { model.state = shown.state }
            if model.label != shown.label { model.label = shown.label }
            if model.detail != shown.detail { model.detail = shown.detail }
            if model.startedAt != shown.startedAt { model.startedAt = shown.startedAt }
            // A permission request auto-opens the island ONCE (rising edge) and auto-collapses when it
            // clears (falling edge). In between the user can freely collapse it — forceExpand no longer
            // pins it open.
            let wasForce = model.forceExpand
            if model.forceExpand != d.forceExpand { model.forceExpand = d.forceExpand }
            if d.forceExpand && !wasForce { setExpanded(true) }
            else if !d.forceExpand && wasForce { setExpanded(false) }
        } else if model.isVisible && !hidePending {
            // Hiding: NEVER retract while the pill is tall — whether pinned open, auto-opened for
            // a permission, or just hovered. De-expand to the slim bar first, then retract it.
            if model.isTall {
                hidePending = true
                openingWork?.cancel(); openingWork = nil
                model.opening = false
                if model.forceExpand { model.forceExpand = false }
                model.collapsing = true   // overrides hover/pin so the pill presents slim
                setExpanded(false)
                let work = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.model.isVisible = false
                        self.model.collapsing = false
                        self.hidePending = false
                        self.hideWork = nil
                        self.windowController.refreshInteractivity()
                    }
                }
                hideWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
            } else {
                model.isVisible = false
            }
        }

        if wasVisible != model.isVisible { windowController.refreshInteractivity() }
    }

    // MARK: expand / collapse (iPhone-style click to open, click away to close)

    private var clickMonitor: Any?

    private func toggleExpanded() { setExpanded(!model.userExpanded) }

    private func setExpanded(_ on: Bool) {
        // Demo/dev pinning (ISLAND_FORCE_EXPAND) must survive clicks elsewhere on the screen.
        if !on, ProcessInfo.processInfo.environment["ISLAND_FORCE_EXPAND"] == "1", !model.collapsing {
            return
        }
        if model.userExpanded != on { model.userExpanded = on }
        windowController.refreshInteractivity()
        if on {
            if clickMonitor == nil {
                // A click anywhere outside our own windows collapses the island.
                clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                    MainActor.assumeIsolated { self?.setExpanded(false) }
                }
            }
        } else if let m = clickMonitor {
            NSEvent.removeMonitor(m)
            clickMonitor = nil
        }
    }

    /// Quit when nothing has been running for a short, debounced grace period.
    private func checkLifecycle(liveCount: Int) {
        let now = Date()
        if now.timeIntervalSince(launchedAt) < launchGrace { return }
        if liveCount > 0 { notNeededSince = nil; return }
        if let since = notNeededSince {
            if now.timeIntervalSince(since) >= idleQuitDelay { NSApp.terminate(nil) }
        } else {
            notNeededSince = now
        }
    }

    /// Move the island to a chosen display (nil = automatic). The setter persists the choice;
    /// relocate() repositions the panel onto the newly-elected screen right away.
    private func chooseDisplay(_ id: CGDirectDisplayID?) {
        NSScreen.preferredDisplayID = id
        windowController.relocate()
    }

    /// Quit gracefully: de-expand to the slim bar, retract into the notch, and only then
    /// terminate — the island must never just vanish (least of all while tall).
    @objc private func quit() {
        guard model.isVisible, !quitting else {
            if !quitting { NSApp.terminate(nil) }
            return
        }
        quitting = true
        pollTimer?.invalidate(); pollTimer = nil   // freeze state; no new decisions mid-goodbye
        hideWork?.cancel(); hideWork = nil
        model.forceExpand = false
        model.collapsing = true                     // slim first…
        setExpanded(false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.isVisible = false        // …then play the retract…
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                    MainActor.assumeIsolated { NSApp.terminate(nil) }  // …then actually exit.
                }
            }
        }
    }
    private var quitting = false

    func applicationWillTerminate(_ notification: Notification) {
        pollTimer?.invalidate()
        pollTimer = nil
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        windowController.tearDown()
        // Only clear the pid file if it is ours — a losing second instance must not erase the
        // winner's liveness marker on its way out.
        if let s = try? String(contentsOf: Island.appPidFile, encoding: .utf8),
           Int32(s.trimmingCharacters(in: .whitespacesAndNewlines)) == ProcessInfo.processInfo.processIdentifier {
            try? FileManager.default.removeItem(at: Island.appPidFile)
        }
    }
}
