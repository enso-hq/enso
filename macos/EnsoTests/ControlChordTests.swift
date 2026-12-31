import Carbon
import Testing
@testable import Enso

/// The text a Ctrl chord hands libghostty, which turns it into the control
/// byte. Inputs are what NSEvent reports for the key with and without Ctrl.
@MainActor
struct ControlChordTests {
    private func text(_ characters: String?, _ withoutControl: String?) -> String? {
        GhosttySurfaceView.controlChordText(characters: characters, withoutControl: withoutControl)
    }

    @Test(arguments: [
        ("US Ctrl+C", "\u{03}", "c"),
        ("AZERTY Ctrl+A, the US Q key", "\u{01}", "a"),
        ("QWERTZ Ctrl+Z, the US Y key", "\u{1A}", "z"),
        ("Dvorak Ctrl+C, the US I key", "\u{03}", "c"),
        ("Ctrl+Space", "\u{00}", " "),
        ("Ctrl+[", "\u{1B}", "["),
    ])
    func letterFollowsTheLayout(_ name: String, characters: String, typed: String) {
        #expect(text(characters, typed) == typed, "\(name)")
    }

    @Test func shiftedChordsKeepTheShiftedCharacter() {
        #expect(text("\u{1F}", "_") == "_")
        #expect(text("\u{1E}", "^") == "^")
        #expect(text("\u{00}", "@") == "@")
    }

    @Test func charactersWithNoControlFormPassThrough() {
        #expect(text("-", "-") == "-")
        #expect(text("/", "/") == "/")
        #expect(text("с", "с") == "с") // Cyrillic: libghostty falls back to the physical key
    }

    @Test(arguments: ["\r", "\t", "\u{19}", "\u{1B}", "\u{7F}", "\u{03}", "\u{F700}", "\u{F704}", "\u{F8FF}", ""])
    func keysThatTypeNoTextSendNone(_ characters: String) {
        #expect(text(characters, characters) == nil)
    }

    @Test func noCharactersSendNone() {
        #expect(text(nil, nil) == nil)
        #expect(text("\u{01}", nil) == nil)
    }

    @Test func chordsWithoutAControlByteStaySilentInAShell() {
        func silent(_ text: String?, _ key: Int, shifted: Bool = false) -> Bool {
            GhosttySurfaceView.wouldTypeEscapeCode(text, shifted: shifted, keyCode: UInt16(key))
        }
        #expect(silent("[", kVK_ANSI_LeftBracket))
        #expect(silent("i", kVK_ANSI_I))
        #expect(silent("m", kVK_ANSI_M))
        #expect(silent("-", kVK_ANSI_Minus))
        #expect(silent("C", kVK_ANSI_C, shifted: true))
        #expect(silent("@", kVK_ANSI_2, shifted: true))

        #expect(!silent("_", kVK_ANSI_Minus, shifted: true))
        #expect(!silent("^", kVK_ANSI_6, shifted: true))
        #expect(!silent("c", kVK_ANSI_C))
        #expect(!silent("c", kVK_ANSI_I)) // Dvorak Ctrl+C
        // Dvorak Ctrl+I: silence would send the US key's Ctrl+G.
        #expect(!silent("i", kVK_ANSI_G))
        #expect(!silent(nil, kVK_ANSI_I))
    }
}
