import SwiftUI
import CoreGraphics
import IslandCore

/// Visual theme of the island. Behavior and hit geometry are identical in every style.
enum IslandStyle: String, CaseIterable {
    case classic
    case slotMachine
    case pitWall
    case blockCraft
    case undersea

    var title: String {
        switch self {
        case .classic:     return "Classic"
        case .slotMachine: return "Slot Machine"
        case .pitWall:     return "F1 Pit Wall"
        case .blockCraft:  return "Block Craft"
        case .undersea:    return "Undersea"
        }
    }

    private static let defaultsKey = "islandStyle"

    /// The persisted choice; ISLAND_STYLE overrides it for demos and screenshots.
    static var saved: IslandStyle {
        get {
            let env = ProcessInfo.processInfo.environment["ISLAND_STYLE"] ?? ""
            let raw = env.isEmpty ? UserDefaults.standard.string(forKey: defaultsKey) : env
            return raw.flatMap(IslandStyle.init(rawValue:)) ?? .classic
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey) }
    }
}

/// What the island is currently showing. The app controller pushes updates into this on each
/// poll; the SwiftUI view observes it. Hover is owned by the view; `forceExpand` lets the
/// controller auto-open the island on an important change (e.g. a permission request).
@MainActor
final class IslandModel: ObservableObject {
    @Published var isVisible = false
    @Published var style: IslandStyle = .saved
    /// Incremented whenever a themed style should replay its entrance: on expansion and on each
    /// slot-machine lever pull.
    @Published var spinCount = 0
    @Published var provider: Provider = .copilot
    @Published var state: AgentState = .idle
    @Published var label: String = ""
    /// Small context under the label, e.g. the file basename ("App.swift"). Empty when none.
    @Published var detail: String = ""
    @Published var startedAt: Double = 0

    /// Every live session, most urgent first. The scalar fields above always describe the one
    /// session the closed bar shows (`displayedId`); with 2+ sessions the expanded drop-down
    /// renders this list instead of the single-session layout.
    @Published var sessions: [SessionInfo] = []
    /// Which session the closed bar is showing (highlighted in the stack).
    @Published var displayedId: String = ""
    /// The session whose terminal window/tab is frontmost right now, marked in the stack.
    @Published var focusedSessionID: String? = nil

    /// The expanded drop-down is the session stack rather than the single-session layout.
    var isMulti: Bool { sessions.count >= 2 }
    /// Finished sessions that are ready for the user.
    var readyCount: Int {
        sessions.filter { $0.state == .done || $0.state == .completed }.count
    }

    /// Current height of the expanded drop-down (the stack grows with the session count).
    /// The window's interactive zone is sized from this, so it must cover the tallest case.
    var dropHeight: CGFloat { isMulti ? Theme.stackDropHeight(sessions.count) : Theme.dropHeight }
    /// Auto-open on an important change (e.g. a permission request).
    @Published var forceExpand = false
    /// The user clicked the island to pin it open (iPhone-style tap to expand / tap to close).
    @Published var userExpanded = false
    /// The pointer is over the island (owned by the view; mirrored here so the controller can
    /// tell whether the pill is currently tall before hiding it).
    @Published var hovering = false
    /// After opening a lone session, keep the island collapsed until the pointer leaves so the
    /// action has visible feedback even when that terminal was already frontmost.
    @Published var suppressHoverUntilExit = false
    /// The session row under the pointer, computed by the AppKit router (SwiftUI hover tracking
    /// is unreliable because the panel only accepts mouse events while the pointer is inside).
    @Published var hoveredSessionID: String? = nil
    /// True while the island is being hidden: forces the slim presentation regardless of
    /// hover/pin, so the retract animation can NEVER play while the pill is tall.
    @Published var collapsing = false
    /// True while the island is emerging from the notch: forces the slim presentation so the
    /// reveal can NEVER play tall either — it slides out slim first, then expands downward
    /// (e.g. for a permission auto-open).
    @Published var opening = false
    /// Whether the island is currently in its expanded presentation. `forceExpand` (a permission
    /// request) only triggers a one-shot auto-open in the controller; it isn't ORed in here, so the
    /// user can always collapse the island back down even while awaiting permission.
    var isExpanded: Bool { userExpanded }

    /// The pill is showing its tall presentation right now. `forceExpand` is only an edge signal
    /// that calls `setExpanded(true)`; including it here would leave an invisible tall hit area
    /// after the user manually collapses a permission prompt.
    var isTall: Bool { (hovering || userExpanded) && !collapsing && !opening }

    /// Top inset (notch height, or menu-bar height on non-notched displays) so the pill tucks
    /// directly under the cutout. @Published so the pill re-lays-out when the display changes.
    @Published var topInset: CGFloat = 32

    /// Width of the physical notch (the camera housing). Content flanks this gap so the island
    /// reads as the notch itself growing. Small synthetic value on non-notched displays.
    @Published var notchWidth: CGFloat = 190

    /// Whether this display actually has a notch (vs. a simulated floating island).
    @Published var hasNotch: Bool = true

    /// Left-click on the island (toggles expand/collapse).
    var onActivate: (() -> Void)?
    /// Click on a session row: focus its terminal.
    var onSelectSession: (String) -> Void = { _ in }

    // Context-menu (right-click) wiring, provided by the app controller.
    var onQuit: () -> Void = {}
    /// Pick which display shows the island; nil means automatic (notched screen, else main).
    var onChooseDisplay: (CGDirectDisplayID?) -> Void = { _ in }

    var showsTimer: Bool { state.isWorking && startedAt > 0 }
}
