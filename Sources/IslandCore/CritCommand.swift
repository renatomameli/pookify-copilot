import Foundation

/// Recognises `crit` invocations that block until the user clicks "Finish Review".
public enum CritCommand {
    /// Label of a session that is waiting on the user's Crit review (shown as ready).
    public static let reviewLabel = "Review in Crit"

    /// Subcommands that return immediately (or are crit's own internals); every other `crit`
    /// invocation (bare, files, flags, live/preview/plan/story/resume, --session, --mr) blocks.
    private static let nonBlocking: Set<String> = [
        "share", "fetch", "unpublish", "install", "config", "check", "pull", "push", "comment",
        "comments", "auth", "stop", "status", "stats", "cleanup", "help", "--help", "-h",
        "--version", "version", "_serve",
    ]

    /// Whether a shell command line runs a blocking Crit review.
    public static func isBlockingReview(_ command: String) -> Bool {
        let separators = CharacterSet(charactersIn: ";|&\n()")
        for segment in command.components(separatedBy: separators) {
            var words = segment.split(whereSeparator: \.isWhitespace).map(String.init)
            while let first = words.first, first.contains("=") || ["exec", "command", "time"].contains(first) {
                words.removeFirst()
            }
            guard let program = words.first, (program as NSString).lastPathComponent == "crit" else { continue }
            if !nonBlocking.contains(words.dropFirst().first ?? "") { return true }
        }
        return false
    }
}
