import AppKit
import Darwin
import Testing
@testable import Enso

/// TabProcess.detect turns shell-integration title events into the sidebar's
/// per-tab process badge. Titles come in three shapes — a preexec command
/// line, an idle prompt (shell name or cwd), and a foreign title an app set
/// itself — and the badge is only trustworthy if commands match, every idle
/// prompt shape clears, and an agent's own retitling keeps its icon alive.
@MainActor
struct TabProcessTests {
    // MARK: - Command lines (shell preexec)

    @Test func commandLineDetectsAgent() {
        #expect(TabProcess.detect(after: nil, title: "claude --continue") == .claude)
        #expect(TabProcess.detect(after: nil, title: "codex resume abc123") == .codex)
        #expect(TabProcess.detect(after: nil, title: "opencode") == .opencode)
    }

    /// A missing image set draws nothing and says nothing at build time.
    @Test func everyBadgeHasArtwork() {
        let processes: [TabProcess] = [
            .claude, .codex, .gemini, .ollama, .opencode, .editor, .remote,
            .git, .runtime, .container, .monitor, .build, .reader, .unknown,
        ]
        let names = processes.map(\.badge) + ["BadgeTerminal", "BadgeSleep"]
        #expect(Set(names).count == 16)
        for name in names {
            #expect(NSImage(named: name)?.size == ProcessBadge.size)
        }
    }

    /// The 14 Dec kit's Adaptive sidebar and neutral terminal gradients.
    @Test func badgeTileMatchesTheDesign() {
        func stops(_ colour: SpaceColour, dark: Bool) -> [[Int]] {
            let palette = SpaceTone.palette(for: colour, dark: dark)
            return BadgeTileStyle.stops(accent: palette.terminalTint, presence: palette.presence, dark: dark)
                .map { [$0.r, $0.g, $0.b].map { Int($0.rounded()) } }
        }
        let purple = SpaceColour(hue: .purple, strength: 3)
        #expect(stops(purple, dark: false) == [[0xF2, 0xF0, 0xF3], [0xE7, 0xE3, 0xEC], [0xD6, 0xD5, 0xDD]])
        #expect(stops(purple, dark: true) == [[0x37, 0x33, 0x3B], [0x2A, 0x25, 0x2E], [0x1D, 0x1B, 0x1F]])
        #expect(stops(.none, dark: false) == [[0xF1, 0xF1, 0xF2], [0xE6, 0xE7, 0xE9], [0xD5, 0xD7, 0xDB]])
        #expect(stops(.none, dark: true) == [[0x36, 0x36, 0x37], [0x29, 0x29, 0x2A], [0x1D, 0x1D, 0x1D]])
    }

    @Test func commandPathsResolveToTheirBasename() {
        #expect(TabProcess.detect(after: nil, title: "/opt/homebrew/bin/claude") == .claude)
        #expect(TabProcess.detect(after: nil, title: "~/bin/nvim notes.md") == .editor)
    }

    @Test func newCommandReplacesPreviousDetection() {
        #expect(TabProcess.detect(after: .claude, title: "htop") == .monitor)
    }

    @Test func unknownCommandKeepsCurrentDetection() {
        // An unrecognized non-path word is indistinguishable from a foreign
        // title, so the current detection survives.
        #expect(TabProcess.detect(after: .editor, title: "frobnicate --all") == .editor)
    }

    @Test func aliasedCommandIsInvisibleToTitleDetection() {
        // The gap the foreground resolver exists to close: preexec reports
        // the alias as typed, so the table can never match it.
        #expect(TabProcess.detect(after: nil, title: "c --continue") == nil)
    }

    // MARK: - Idle prompts (issue #34: the badge used to latch here)

    /// Shell integration reports the cwd as the idle title: zsh prints "~",
    /// "~/a/b", "/x/y", or "…/a/b/c" for deep paths; bash uses \w. Every
    /// shape must clear the badge — before #34 only bare "~" and absolute
    /// paths did, so any tab whose cwd lived under home kept a stale icon.
    @Test(arguments: [
        "~",
        "~/dev/enso",
        "/etc",
        "/Users/dev/project",
        "…/dev-projects/enso/macos",
        "…",
    ])
    func idlePromptClearsDetection(title: String) {
        #expect(TabProcess.detect(after: .claude, title: title) == nil)
    }

    @Test func idleShellNameClearsDetection() {
        #expect(TabProcess.detect(after: .codex, title: "zsh") == nil)
        #expect(TabProcess.detect(after: .codex, title: "-zsh") == nil)
        #expect(TabProcess.detect(after: .git, title: "fish") == nil)
    }

    /// Login shells rewrite argv[0] with a leading dash, and some shells
    /// report that as the idle title ("-fish"). Normalization must strip it
    /// before the idle-shell lookup, for every shell — not just the two
    /// dashed names the old set happened to list.
    @Test(arguments: ["-fish", "-bash", "-sh", "dash", "ksh", "tcsh"])
    func loginShellTitleClearsDetection(title: String) {
        #expect(TabProcess.detect(after: .claude, title: title) == nil)
    }

    // MARK: - Foreign titles (apps retitling themselves)

    /// Claude Code retitles constantly while running; those foreign titles
    /// must keep the badge alive until the shell prompts again.
    @Test func foreignTitleKeepsCurrentDetection() {
        #expect(TabProcess.detect(after: .claude, title: "✳ Fixing the sidebar badge") == .claude)
    }

    @Test func foreignTitleAloneDetectsNothing() {
        #expect(TabProcess.detect(after: nil, title: "✳ Some agent status") == nil)
    }

    // MARK: - Lifecycle

    /// The whole point of the badge: launch, retitle, exit, next command —
    /// the icon follows the foreground process the entire way.
    @Test func badgeTracksTheForegroundProcessAcrossALifecycle() {
        var process: TabProcess?
        process = TabProcess.detect(after: process, title: "~/dev/enso") // fresh prompt
        #expect(process == nil)
        process = TabProcess.detect(after: process, title: "claude") // preexec
        #expect(process == .claude)
        process = TabProcess.detect(after: process, title: "✳ Reticulating splines") // agent retitle
        #expect(process == .claude)
        process = TabProcess.detect(after: process, title: "~/dev/enso") // agent exited
        #expect(process == nil)
        process = TabProcess.detect(after: process, title: "htop") // next command
        #expect(process == .monitor)
    }
}

/// The foreground path takes the resolver's identity-based resolution, not
/// raw names: `.idle` clears unconditionally, `.running`
/// walks the table best-first, `.unresolved` makes no claim.
struct TabProcessForegroundDetectionTests {
    @Test func firstTableHitWins() {
        #expect(TabProcess.detect(after: nil, foreground: .running(["claude", "2.1.209"])) == .claude)
        #expect(TabProcess.detect(after: .claude, foreground: .running(["ssh"])) == .remote)
    }

    @Test func identityBasedIdleClears() {
        // "Idle" is the resolver's explicit leader-pid == shell-pid signal,
        // never inferred from a shell-looking candidate name.
        #expect(TabProcess.detect(after: .claude, foreground: .idle) == nil)
    }

    @Test func shellNamedCandidatesDoNotClear() {
        // A non-exec wrapper script (`bash ~/bin/cl` running claude) makes
        // bash the foreground group leader. Shell names used to hit
        // idleShells and clear a live badge; with idle decided by identity,
        // they walk the table like any other candidate.
        #expect(TabProcess.detect(after: .claude, foreground: .running(["cl", "claude", "bash", "bash"])) == .claude)
        #expect(TabProcess.detect(after: .claude, foreground: .running(["cl", "mytool", "bash", "bash"])) == .unknown)
    }

    @Test func dashPrefixedCandidatesAreNormalizedForTheTable() {
        // Login shells rewrite argv[0] with a leading dash; any candidate
        // reaching detect un-stripped must still match the table.
        #expect(TabProcess.detect(after: nil, foreground: .running(["-ssh"])) == .remote)
    }

    @Test func unknownForegroundReplacesStaleBadge() {
        // Changed behavior: foreground data is authoritative, unlike
        // foreign titles. If the live non-shell foreground misses the
        // table, the old table badge is stale by definition — show the
        // bold terminal instead of keeping it. (A running claude is safe:
        // its argv[0] stays "claude" and wins before the "2.1.209" proc
        // title is ever consulted.)
        #expect(TabProcess.detect(after: .claude, foreground: .running(["2.1.209"])) == .unknown)
    }

    @Test func unknownForegroundFromCleanSlateShowsItsOwnBadge() {
        // A live non-shell process we don't recognize still shouldn't read
        // as idle.
        #expect(TabProcess.detect(after: nil, foreground: .running(["mytool"])) == .unknown)
        #expect(TabProcess.unknown.badge != "BadgeTerminal")
    }

    @Test func unresolvedKeepsCurrent() {
        // A session the resolver never mapped carries no evidence either way.
        #expect(TabProcess.detect(after: .git, foreground: .unresolved) == .git)
        #expect(TabProcess.detect(after: nil, foreground: .unresolved) == nil)
    }

    @Test func runningWithoutNamesKeepsCurrent() {
        // The leader vanished between reads: something ran, but there is no
        // name evidence against the current badge.
        #expect(TabProcess.detect(after: .git, foreground: .running([])) == .git)
    }
}
