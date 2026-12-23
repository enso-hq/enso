import AppKit
import Testing
@testable import Enso

/// ⌘W closes a tab only when the terminal window is the one in front.
@MainActor
struct CloseShortcutTests {
    private func window() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test func terminalWindowIsNeverTheOneToClose() {
        let keyWindow = KeyWindow()
        let terminal = window()
        keyWindow.addTerminalWindow(terminal)
        #expect(keyWindow.secondaryWindow(for: terminal) == nil)
        #expect(keyWindow.secondaryWindow(for: nil) == nil)
    }

    @Test func anotherWindowIsClosedInsteadOfATab() {
        let keyWindow = KeyWindow()
        let terminal = window()
        let settings = window()
        keyWindow.addTerminalWindow(terminal)
        #expect(keyWindow.secondaryWindow(for: settings) === settings)
    }

    @Test func popoverOverTheTerminalBelongsToIt() {
        let keyWindow = KeyWindow()
        let terminal = window()
        let popover = window()
        keyWindow.addTerminalWindow(terminal)
        terminal.addChildWindow(popover, ordered: .above)
        defer { terminal.removeChildWindow(popover) }
        #expect(keyWindow.secondaryWindow(for: popover) == nil)
    }
}
