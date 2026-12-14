import AppKit
import Carbon.HIToolbox
import Testing
@testable import KeylyLogic

/// "Reset hotkeys" must not give one key two holders: a default that a snippet, app or custom
/// module holds by now is not written, and the screen learns who holds it.
struct HotKeyResetPlanTests {

    private let layoutL = KeyCombo(keyCode: UInt16(kVK_ANSI_L), modifiers: [.command, .option])
    private let voiceR = KeyCombo(keyCode: UInt16(kVK_ANSI_R), modifiers: [.command, .option])
    private let f5 = KeyCombo(keyCode: UInt16(kVK_F5), modifiers: [])
    private let snippetOwner = HotKeyConflictOwner.snippet(id: UUID(), title: "адрес")

    private var defaults: [(key: String, combo: KeyCombo)] {
        [("layout", layoutL), ("voice", voiceR)]
    }

    @Test("Ничего не занято — все исходные пишутся, пропусков нет")
    func nothingTakenRestoresAll() {
        let plan = HotKeyResetPlan.make(defaults: defaults, current: { _ in nil }, outsideOwner: { _ in nil })
        #expect(plan.writes == [.init(key: "layout", combo: layoutL), .init(key: "voice", combo: voiceR)])
        #expect(plan.skipped.isEmpty)
    }

    @Test("Занятое исходное не пишется и называет хозяина; у поля остаётся прежнее")
    func takenDefaultIsSkippedAndFieldKeepsItsShortcut() {
        let plan = HotKeyResetPlan.make(
            defaults: defaults,
            current: { $0 == "layout" ? f5 : nil },
            outsideOwner: { $0 == layoutL ? snippetOwner : nil })
        #expect(plan.writes == [.init(key: "voice", combo: voiceR)])
        #expect(plan.skipped == [.init(key: "layout", combo: layoutL, owner: snippetOwner, left: f5)])
    }

    @Test("Прежнее сочетание, ставшее чужим исходным, снимается — иначе вышел бы дубль")
    func keptShortcutCollidingWithRestoredDefaultIsCleared() {
        // Someone had moved ⌥⌘R to layout; layout's own ⌥⌘L is now a snippet's.
        let plan = HotKeyResetPlan.make(
            defaults: defaults,
            current: { $0 == "layout" ? voiceR : nil },
            outsideOwner: { $0 == layoutL ? snippetOwner : nil })
        #expect(plan.writes == [.init(key: "voice", combo: voiceR), .init(key: "layout", combo: nil)])
        #expect(plan.skipped.first?.left == nil)
    }

    @Test("Пустое поле с занятым исходным остаётся пустым")
    func emptyFieldWithTakenDefaultStaysEmpty() {
        let plan = HotKeyResetPlan.make(
            defaults: defaults,
            current: { _ in nil },
            outsideOwner: { $0 == voiceR ? snippetOwner : nil })
        #expect(plan.writes == [.init(key: "layout", combo: layoutL)])
        #expect(plan.skipped == [.init(key: "voice", combo: voiceR, owner: snippetOwner, left: nil)])
    }
}
