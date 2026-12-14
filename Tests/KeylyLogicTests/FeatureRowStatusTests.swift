import Foundation
import Testing
@testable import KeylyLogic

/// A wrong rule here lies on the screen whose whole job is "what works and what to set up": "working"
/// under a "Readiness" card that says nothing can work, or "key needed" on a layout switch that has none.
struct FeatureRowStatusTests {

    private typealias Status = FeatureRowStatus
    private typealias Part = FeatureRowStatus.Part

    private let layout = Part(name: "layout", isEnabled: true, reason: nil, shortcut: "⌥⌘L")
    private let typos = Part(name: "typos", isEnabled: true, reason: nil, shortcut: "⌥⌘E")
    private let voice = Part(name: "voice", isEnabled: true, reason: nil, shortcut: "⌥⌘R", usesMicrophone: true)

    private func resolve(_ parts: [Part], isEmpty: Bool = false, shared: Status.SharedBreakage? = nil,
                         micMissing: Bool = false) -> Status {
        Status.resolve(parts, isEmpty: isEmpty, shared: shared, microphoneMissing: micMissing)
    }

    @Test("Всё включено и настроено — работает, с сочетаниями всех частей")
    func allWorks() {
        #expect(resolve([layout, typos]) == .works(shortcuts: ["⌥⌘L", "⌥⌘E"]))
        #expect(resolve([voice]) == .works(shortcuts: ["⌥⌘R"]))
    }

    @Test("Часть без своего сочетания (запуск приложений) — работает без клавиш")
    func worksWithoutShortcut() {
        let launcher = Part(name: "apps", isEnabled: true, reason: nil, shortcut: nil)
        #expect(resolve([launcher]) == .works(shortcuts: []))
    }

    @Test("Пустой список (команд, сниппетов) — «ещё нет», даже при общей поломке")
    func emptyListIsNone() {
        let snippets = Part(name: "snippets", isEnabled: false, reason: nil, shortcut: nil)
        #expect(resolve([snippets], isEmpty: true) == .none)
        #expect(resolve([snippets], isEmpty: true, shared: .noAccess) == .none)
    }

    @Test("Всё выключено — «выключено», общая поломка и микрофон этого не меняют")
    func offOutranksBreakages() {
        var v = voice
        v.isEnabled = false
        #expect(resolve([v]) == .off)
        #expect(resolve([v], shared: .keysNotArriving, micMissing: true) == .off)
    }

    @Test("Нет доступа — ни одна строка не «работает» и не показывает сочетаний")
    func noAccessBreaksEveryRow() {
        #expect(resolve([layout, typos], shared: .noAccess) == .broken(.noAccess))
        #expect(resolve([voice], shared: .noAccess) == .broken(.noAccess))
    }

    @Test("Нажатия не доходят — тоже общая поломка, сильнее своих причин строки")
    func deadTapBreaksEveryRow() {
        var t = typos
        t.reason = "key needed"
        #expect(resolve([layout, t], shared: .keysNotArriving) == .broken(.keysNotArriving))
    }

    @Test("Общая поломка: без доступа называется доступ, а не мёртвый перехват")
    func accessNamedBeforeDeadTap() {
        #expect(Status.sharedBreakage(noAccess: true, keysNotArriving: true) == .noAccess)
        #expect(Status.sharedBreakage(noAccess: false, keysNotArriving: true) == .keysNotArriving)
        #expect(Status.sharedBreakage(noAccess: false, keysNotArriving: false) == nil)
    }

    @Test("Нет микрофона — голосу «настроить: нет доступа к микрофону», раньше его собственной причины")
    func microphoneBlocksVoice() {
        #expect(resolve([voice], micMissing: true) == .setup(.noMicrophone))
        var v = voice
        v.reason = "shortcut needed"
        #expect(resolve([v], micMissing: true) == .setup(.noMicrophone))
    }

    @Test("Нет микрофона — функциям без микрофона это не мешает")
    func microphoneIgnoredByOthers() {
        #expect(resolve([layout, typos], micMissing: true) == .works(shortcuts: ["⌥⌘L", "⌥⌘E"]))
    }

    @Test("Своя причина у единственной части — «настроить: причина»")
    func ownReason() {
        var v = voice
        v.reason = "model not downloaded"
        #expect(resolve([v]) == .setup(.setting("model not downloaded")))
    }

    @Test("Новичок без ключа: раскладка работает со своим сочетанием, опечатки названы с причиной")
    func halfWorks() {
        var t = typos
        t.reason = "key needed"
        #expect(resolve([layout, t])
                == .partly(shortcuts: ["⌥⌘L"], blockedPart: "typos", blocker: .setting("key needed")))
    }

    @Test("Не работает первая половина — то же правило в обратную сторону")
    func otherHalfWorks() {
        var l = layout
        l.reason = "shortcut needed"
        l.shortcut = nil
        #expect(resolve([l, typos])
                == .partly(shortcuts: ["⌥⌘E"], blockedPart: "layout", blocker: .setting("shortcut needed")))
    }

    @Test("Не работают обе половины — «настроить» по первой, без сочетаний")
    func bothBlocked() {
        var l = layout
        l.reason = "shortcut needed"
        var t = typos
        t.reason = "key needed"
        #expect(resolve([l, t]) == .setup(.setting("shortcut needed")))
    }

    @Test("Сломанный ключ опечаток: раскладка работает со своим сочетанием, опечатки — «ключ не подошёл»")
    func brokenKeyHalf() {
        var t = typos
        t.keyBroken = true
        #expect(resolve([layout, t]) == .partly(shortcuts: ["⌥⌘L"], blockedPart: "typos", blocker: .keyBroken))
    }

    @Test("Сломанный ключ у единственной части — не «работает», а причина ключа")
    func brokenKeyWholeRow() {
        var v = voice
        v.keyBroken = true
        #expect(resolve([v]) == .setup(.keyBroken))
    }

    @Test("Сломанный ключ важнее своей причины части, микрофон — важнее ключа")
    func brokenKeyOrder() {
        var v = voice
        v.keyBroken = true
        v.reason = "shortcut needed"
        #expect(resolve([v]) == .setup(.keyBroken))
        #expect(resolve([v], micMissing: true) == .setup(.noMicrophone))
        #expect(resolve([v], shared: .noAccess) == .broken(.noAccess))
    }

    @Test("Сломанный ключ у выключенной части в вердикт не входит")
    func brokenKeyOffPart() {
        var t = typos
        t.isEnabled = false
        t.keyBroken = true
        #expect(resolve([layout, t]) == .works(shortcuts: ["⌥⌘L"]))
    }

    @Test("Ключ опечаток и своих команд: сломан там, где выбран")
    func keyBreakageErrorFixAndCommands() {
        let on = UUID(), off = UUID()
        let b = Status.keyBreakage(uses: [.errorFix, .customModule(on)], voiceInCloud: true,
                                   processingUsesAI: true, enabledCommands: [on])
        #expect(b == Status.KeyBreakage(errorFix: true, voice: false, commands: true))
        // A command that is off is not silenced — it was not going to run.
        let offOnly = Status.keyBreakage(uses: [.customModule(off)], voiceInCloud: true,
                                         processingUsesAI: true, enabledCommands: [on])
        #expect(offOnly == Status.KeyBreakage())
    }

    @Test("Ключ распознавания глушит голос только в облаке")
    func keyBreakageRecognition() {
        #expect(Status.keyBreakage(uses: [.voice(.recognition)], voiceInCloud: true, processingUsesAI: true,
                                   enabledCommands: []).voice)
        #expect(!Status.keyBreakage(uses: [.voice(.recognition)], voiceInCloud: false, processingUsesAI: true,
                                    enabledCommands: []).voice)
    }

    @Test("Ключ обработки глушит голос только при обработке через AI")
    func keyBreakageProcessing() {
        #expect(Status.keyBreakage(uses: [.voice(.processing)], voiceInCloud: false, processingUsesAI: true,
                                   enabledCommands: []).voice)
        #expect(!Status.keyBreakage(uses: [.voice(.processing)], voiceInCloud: true, processingUsesAI: false,
                                    enabledCommands: []).voice)
    }

    @Test("Один ключ на распознавание и обработку: глушит, если нужен хоть одной половине")
    func keyBreakageBoth() {
        #expect(Status.keyBreakage(uses: [.voice(.both)], voiceInCloud: false, processingUsesAI: true,
                                   enabledCommands: []).voice)
        #expect(Status.keyBreakage(uses: [.voice(.both)], voiceInCloud: true, processingUsesAI: false,
                                   enabledCommands: []).voice)
        // On this Mac, as spoken: the key is bound but never called.
        #expect(!Status.keyBreakage(uses: [.voice(.both)], voiceInCloud: false, processingUsesAI: false,
                                    enabledCommands: []).voice)
    }

    @Test("Ключ, который нигде не используется, ничего не глушит")
    func keyBreakageNoUses() {
        #expect(Status.keyBreakage(uses: [], voiceInCloud: true, processingUsesAI: true,
                                   enabledCommands: []) == Status.KeyBreakage())
    }

    @Test("Выключенная половина в вердикт не входит: ни её причина, ни её сочетание")
    func offHalfIgnored() {
        var t = typos
        t.isEnabled = false
        t.reason = "key needed"
        #expect(resolve([layout, t]) == .works(shortcuts: ["⌥⌘L"]))
        var l = layout
        l.isEnabled = false
        var t2 = typos
        t2.reason = "key needed"
        #expect(resolve([l, t2]) == .setup(.setting("key needed")))
    }
}
