import Foundation

/// What Enso Server reports in a session's pty foreground — the input to
/// `TabProcess.detect(after:foreground:)`.
enum ForegroundResolution: Equatable {
    /// The session's shell isn't mapped yet: nothing readable has ever
    /// carried its marker, so the resolver makes no claim either way.
    case unresolved
    /// The foreground process group leader IS the session's own shell —
    /// nothing is running. Decided by pid identity, never by a shell-looking
    /// name, which a wrapper script (`bash ~/bin/cl`) would spoof.
    case idle
    /// Something other than the shell holds the foreground; command-name
    /// candidates, best-first. Can be empty when the leader vanished
    /// mid-read.
    case running([String])
}

enum ForegroundProcessResolver {
    /// Injected into every surface's environment at spawn (lowercased tab
    /// UUID, matching the agent-shim convention); how a session's processes
    /// are recognized among this app's descendants.
    static let sessionMarkerKey = "ENSO_TAB_ID"

    /// Canonical marker value for a tab: the lowercased UUID (the agent
    /// shims read it in this shape too). The one definition every injector
    /// and lookup shares, so the convention can't drift.
    static func marker(forTab id: UUID) -> String {
        id.uuidString.lowercased()
    }
}
