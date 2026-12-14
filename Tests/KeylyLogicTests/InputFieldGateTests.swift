import Foundation
import Testing
@testable import KeylyLogic

/// The strict field check of layout switch and typo fix. A wrong "yes" spoils the user's input
/// (keys typed into a file list, a web page or an open menu), a wrong "no" makes the feature look
/// broken in a real field. Each case below is a state measured live.
struct InputFieldGateTests {

    typealias Gate = InputFieldGate

    @Test("Поле доказано фокусом — обе функции работают (TextEdit, Telegram, поле в Chrome)")
    func provenFocusProceeds() {
        let facts = Gate.Facts(focus: .proven)
        #expect(Gate.decide(.layoutSwitch, facts) == .proceed)
        #expect(Gate.decide(.errorFix, facts) == .proceed)
        #expect(Gate.decide(.errorFix, facts).allowsSelectAll)
    }

    @Test("Открытое меню сильнее доказанного поля: фокус под меню врёт")
    func menuBeatsProvenField() {
        // TextEdit with its File menu open: AX still answered caret, keys would go to the menu.
        let facts = Gate.Facts(menuOpen: true, focus: .proven, echo: .confirmed)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.menuOpen))
        #expect(Gate.decide(.errorFix, facts) == .refuse(.menuOpen))
    }

    @Test("Меню сильнее и терминала")
    func menuBeatsTerminal() {
        let facts = Gate.Facts(menuOpen: true, focusIsTerminal: true)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.menuOpen))
    }

    @Test("Терминал: раскладка — свой путь, опечатки — отказ со своей причиной")
    func terminal() {
        // The terminal's input is a read-only text area: without this branch it would be "no field".
        let facts = Gate.Facts(focusIsTerminal: true, focus: .notField)
        #expect(Gate.decide(.layoutSwitch, facts) == .terminalRetype)
        #expect(Gate.decide(.errorFix, facts) == .refuse(.terminal))
    }

    @Test("Не поле: Finder, рабочий стол, текст веб-страницы — отказ")
    func notFieldRefuses() {
        let facts = Gate.Facts(focus: .notField)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.noField))
        #expect(Gate.decide(.errorFix, facts) == .refuse(.noField))
    }

    @Test("Эхо набора доказывает поле, даже когда доступность молчит")
    func echoProvesSilentField() {
        let facts = Gate.Facts(focus: .silent, echo: .confirmed)
        #expect(Gate.decide(.layoutSwitch, facts) == .proceed)
        #expect(Gate.decide(.errorFix, facts) == .proceed)
    }

    @Test("Явное «не поле» эхом не перебивается: старое слово могло совпасть с текстом перед кареткой")
    func echoDoesNotOverturnNotField() {
        let facts = Gate.Facts(focus: .notField, echo: .confirmed)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.noField))
        #expect(Gate.decide(.errorFix, facts) == .refuse(.noField))
    }

    /// The reason differs from "not a field": the user may be typing in a field the app hides
    /// from the system, and "no text field" would be a lie to them.
    @Test("Программа молчит и эха нет — отказ, а не угадывание по имени; причина — «поле не видно»")
    func silentWithoutEchoRefuses() {
        let facts = Gate.Facts(focus: .silent, echo: .noEvidence)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.fieldUnseen))
        #expect(Gate.decide(.errorFix, facts) == .refuse(.fieldUnseen))
    }

    @Test("Семейство VS Code молчит намеренно — поведение «как раньше», без ⌘A")
    func silentByDesignIsLegacy() {
        let facts = Gate.Facts(focus: .silent, axSilentByDesign: true)
        #expect(Gate.decide(.layoutSwitch, facts) == .legacy)
        #expect(Gate.decide(.errorFix, facts) == .legacy)
        #expect(!Gate.decide(.errorFix, facts).allowsSelectAll)
    }

    @Test("Если VS Code сам отдал поле — обычный путь, ⌘A можно")
    func silentByDesignButProven() {
        let facts = Gate.Facts(focus: .proven, axSilentByDesign: true)
        #expect(Gate.decide(.errorFix, facts) == .proceed)
    }

    @Test("Семейство VS Code с явным «не поле» (боковая панель) — отказ")
    func silentByDesignNotField() {
        let facts = Gate.Facts(focus: .notField, axSilentByDesign: true)
        #expect(Gate.decide(.layoutSwitch, facts) == .refuse(.noField))
    }

    @Test("⌘A разрешён только при обычном пути")
    func selectAllOnlyOnProceed() {
        #expect(Gate.Verdict.proceed.allowsSelectAll)
        #expect(!Gate.Verdict.legacy.allowsSelectAll)
        #expect(!Gate.Verdict.terminalRetype.allowsSelectAll)
        #expect(!Gate.Verdict.refuse(.noField).allowsSelectAll)
    }
}

/// The typed-text echo: a positive signal only.
struct TypedEchoTests {

    @Test("Набранное стоит перед кареткой — подтверждено")
    func confirmed() {
        #expect(TypedEcho.judge(textBeforeCaret: "Привет ghbdtn", typed: "ghbdtn") == .confirmed)
    }

    @Test("Сравнивается только хвост: длинный набор с давней автозаменой всё равно подтверждается")
    func comparesTail() {
        #expect(TypedEcho.judge(textBeforeCaret: "Teh quick brown", typed: "the quick brown") == .confirmed)
    }

    @Test("Пробел и неразрывный пробел в конце не мешают")
    func trailingSpaces() {
        #expect(TypedEcho.judge(textBeforeCaret: "ghbdtn\u{00A0}", typed: "ghbdtn ") == .confirmed)
        #expect(TypedEcho.judge(textBeforeCaret: "ghbdtn", typed: "ghbdtn ") == .confirmed)
    }

    @Test("Текст недоступен или ничего не набрано — нет доказательства")
    func noEvidence() {
        #expect(TypedEcho.judge(textBeforeCaret: nil, typed: "ghbdtn") == .noEvidence)
        #expect(TypedEcho.judge(textBeforeCaret: "ghbdtn", typed: "") == .noEvidence)
        #expect(TypedEcho.judge(textBeforeCaret: "ghbdtn", typed: "   ") == .noEvidence)
    }

    @Test("Несовпадение — не «не поле», а «нет доказательства»")
    func mismatch() {
        #expect(TypedEcho.judge(textBeforeCaret: "something else", typed: "ghbdtn") == .noEvidence)
    }
}

/// What an app is built on, from its bundle layout.
struct AppAnatomyTests {

    private func makeBundle(_ paths: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("anatomy-\(UUID().uuidString).app")
        for path in paths {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(path),
                                                    withIntermediateDirectories: true)
        }
        return root
    }

    @Test("Electron + out/vs — семейство VS Code (Cursor, Windsurf и прочие форки так же)")
    func vscodeFamily() throws {
        let url = try makeBundle(["Contents/Frameworks/Electron Framework.framework",
                                  "Contents/Resources/app/out/vs"])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AppAnatomy.kind(ofBundleAt: url) == .vscodeFamily)
    }

    @Test("Electron без out/vs — обычное Electron-приложение")
    func electron() throws {
        let url = try makeBundle(["Contents/Frameworks/Electron Framework.framework",
                                  "Contents/Resources/app.asar.unpacked"])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AppAnatomy.kind(ofBundleAt: url) == .electron)
    }

    @Test("«<Имя> Framework.framework» без Electron — браузер на Chromium")
    func chromium() throws {
        let url = try makeBundle(["Contents/Frameworks/Google Chrome Framework.framework/Resources/icudtl.dat"])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AppAnatomy.kind(ofBundleAt: url) == .chromiumBrowser)
    }

    @Test("Фреймворк с пробелом в имени, но без данных ICU Chromium — не браузер (флаг не уйдёт AppKit)")
    func spacedFrameworkWithoutChromium() throws {
        let url = try makeBundle(["Contents/Frameworks/Acme Rendering Framework.framework/Resources"])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AppAnatomy.kind(ofBundleAt: url) == .other)
    }

    @Test("Обычные фреймворки без пробела в имени — не Chromium")
    func appKit() throws {
        let url = try makeBundle(["Contents/Frameworks/Sparkle.framework"])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AppAnatomy.kind(ofBundleAt: url) == .other)
        #expect(AppAnatomy.kind(ofBundleAt: nil) == .other)
    }
}
