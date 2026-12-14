import Carbon.HIToolbox
import Testing
@testable import KeylyLogic

/// The welcome guide names a combination by words on first mention: "Option ⌥ + Command ⌘ + L".
/// A wrong order or a lost modifier would send a newcomer to press the wrong keys, silently.
struct KeyComboWordsTests {

    /// What a person reads: non-breaking spaces shown as plain ones.
    private func read(_ combo: KeyCombo) -> String {
        combo.spelledOut.replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test("Сочетание мастера по умолчанию — словами и значками, в порядке macOS")
    func defaultLayoutCombo() {
        let combo = KeyCombo(keyCode: UInt16(kVK_ANSI_L), modifiers: [.command, .option])
        #expect(read(combo) == "Option ⌥ + Command ⌘ + L")
    }

    @Test("Все четыре модификатора — Control, Option, Shift, Command")
    func allModifiersInSystemOrder() {
        let combo = KeyCombo(keyCode: UInt16(kVK_ANSI_Z), modifiers: [.shift, .command, .control, .option])
        #expect(read(combo) == "Control ⌃ + Option ⌥ + Shift ⇧ + Command ⌘ + Z")
    }

    @Test("Одиночная клавиша — без плюсов")
    func singleKeyHasNoJoiner() {
        let combo = KeyCombo(keyCode: UInt16(kVK_F5), modifiers: [])
        #expect(combo.spelledOut == "F5")
    }

    @Test("Клавиша берётся та же, что в значке сочетания")
    func keyMatchesKeycap() {
        let combo = KeyCombo(keyCode: UInt16(kVK_Space), modifiers: [.control])
        #expect(read(combo) == "Control ⌃ + ␣")
        #expect(combo.description == "⌃␣")
    }

    @Test("Строка переносится только после «+»: имя не отрывается от значка, «+ Z» не начинает строку")
    func breaksOnlyAfterPlus() {
        let combo = KeyCombo(keyCode: UInt16(kVK_ANSI_Z), modifiers: [.command, .option])
        let breakable = combo.spelledOut.split(separator: " ", omittingEmptySubsequences: false)
        #expect(breakable == ["Option\u{00A0}⌥\u{00A0}+", "Command\u{00A0}⌘\u{00A0}+", "Z"])
    }
}
