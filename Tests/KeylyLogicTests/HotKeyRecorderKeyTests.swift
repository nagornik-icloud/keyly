import AppKit
import Carbon.HIToolbox
import Testing
@testable import KeylyLogic

/// What a press means while the hotkey field records. The cost of a mistake is system-wide: a
/// recorded bare ⎋ stops Esc working in every app while Keyly runs.
struct HotKeyRecorderKeyTests {

    private func verdict(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags = []) -> HotKeyRecorderKey.Verdict {
        HotKeyRecorderKey.verdict(keyCode: UInt16(keyCode), modifiers: modifiers)
    }

    @Test("Голый Esc — отмена записи, а не сочетание ⎋")
    func bareEscCancels() {
        #expect(verdict(kVK_Escape) == .cancel)
    }

    @Test("Голые Backspace и Forward Delete снимают сочетание")
    func bareDeleteKeysClear() {
        #expect(verdict(kVK_Delete) == .clear)
        #expect(verdict(kVK_ForwardDelete) == .clear)
    }

    @Test("Fn и Caps Lock не делают клавишу сочетанием: Fn+⌫ на ноутбуке — это Forward Delete")
    func nonShortcutFlagsAreIgnored() {
        #expect(verdict(kVK_ForwardDelete, [.function]) == .clear)
        #expect(verdict(kVK_Escape, [.capsLock]) == .cancel)
    }

    @Test("С модификатором Esc и Backspace — обычные сочетания")
    func modifiedKeysAreAssigned() {
        #expect(verdict(kVK_Delete, [.command, .option])
                == .assign(KeyCombo(keyCode: UInt16(kVK_Delete), modifiers: [.command, .option])))
        #expect(verdict(kVK_Escape, [.shift])
                == .assign(KeyCombo(keyCode: UInt16(kVK_Escape), modifiers: [.shift])))
    }

    @Test("Остальные клавиши записываются, модификаторы — только ⌘⌥⌃⇧")
    func otherKeysAreAssigned() {
        #expect(verdict(kVK_ANSI_L, [.command, .option, .function])
                == .assign(KeyCombo(keyCode: UInt16(kVK_ANSI_L), modifiers: [.command, .option])))
        // A bare F5 stays assignable: bare keys are allowed with a warning.
        #expect(verdict(kVK_F5) == .assign(KeyCombo(keyCode: UInt16(kVK_F5), modifiers: [])))
    }
}
