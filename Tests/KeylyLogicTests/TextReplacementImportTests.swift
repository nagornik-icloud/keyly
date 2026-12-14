import Foundation
import Testing
@testable import KeylyLogic

/// Bringing macOS "Text Replacements" into snippets: read the system list, refuse what
/// the snippet editor would refuse, and never duplicate on a second import.
struct TextReplacementImportTests {

    private typealias Item = TextReplacementImport.Item

    // MARK: - Reading the system list

    @Test("Читается тот вид, в котором macOS хранит замены: replace / with / on")
    func parsesSystemShape() {
        let raw: [Any] = [
            ["on": 1, "replace": "omw", "with": "On my way!"],
            ["on": 1, "replace": "  адр ", "with": "Москва, ул. Ленина, 1"],
        ]
        #expect(TextReplacementImport.parse(raw) == [
            Item(shortcut: "omw", phrase: "On my way!"),
            Item(shortcut: "адр", phrase: "Москва, ул. Ленина, 1"),
        ])
    }

    @Test("Пустые, сломанные и выключенные записи не считаются заменами")
    func skipsBrokenEntries() {
        let raw: [Any] = [
            ["replace": "", "with": "x"],
            ["replace": "aa", "with": "   "],
            ["replace": "bb"],
            ["with": "only phrase"],
            ["replace": 5, "with": "number"],
            "not a dictionary",
            ["on": 0, "replace": "off", "with": "switched off"],
            ["replace": "ok", "with": "kept"],
        ]
        #expect(TextReplacementImport.parse(raw) == [Item(shortcut: "ok", phrase: "kept")])
        #expect(TextReplacementImport.parse(nil).isEmpty)
    }

    @Test("Список берётся из настроек по ключу NSUserDictionaryReplacementItems")
    func readsFromDefaults() {
        let defaults = InMemoryDefaults()
        defaults.set([["on": 1, "replace": "sig", "with": "Best regards"]],
                     forKey: TextReplacementImport.defaultsKey)
        #expect(TextReplacementImport.systemItems(from: defaults) == [Item(shortcut: "sig", phrase: "Best regards")])
    }

    // MARK: - Planning

    @Test("Новые замены становятся сниппетами: то же сокращение, «после пробела или Enter», без имени")
    func newItemsBecomeSnippets() {
        let plan = TextReplacementImport.plan([Item(shortcut: "omw", phrase: "On my way!")], existing: [])
        #expect(plan.toAdd == [Item(shortcut: "omw", phrase: "On my way!")])
        #expect(plan.alreadyThere == 0)
        #expect(plan.skipped.isEmpty)

        let snippet = TextReplacementImport.snippet(for: plan.toAdd[0])
        #expect(snippet.name == nil)
        #expect(snippet.content == "On my way!")
        #expect(snippet.triggers == ["omw"])
        #expect(snippet.triggerMode == .afterSeparator)
        #expect(snippet.isEnabled)
    }

    @Test("Повторный перенос ничего не добавляет — дублей нет")
    func secondImportAddsNothing() {
        let items = [Item(shortcut: "omw", phrase: "On my way!"), Item(shortcut: "sig", phrase: "Best regards")]
        let first = TextReplacementImport.plan(items, existing: [])
        let imported = first.toAdd.map(TextReplacementImport.snippet(for:))
        let second = TextReplacementImport.plan(items, existing: imported)
        #expect(second.toAdd.isEmpty)
        #expect(second.alreadyThere == 2)
        #expect(second.skipped.isEmpty)
    }

    @Test("Уже заведённый руками сниппет с тем же сокращением и текстом считается перенесённым")
    func sameAbbreviationAndTextIsAlreadyThere() {
        let existing = [Snippet(content: "On my way!", triggers: ["OMW"])]
        let plan = TextReplacementImport.plan([Item(shortcut: "omw", phrase: "On my way!")], existing: existing)
        #expect(plan.toAdd.isEmpty)
        #expect(plan.alreadyThere == 1)
    }

    @Test("Сокращение занято другим текстом — не переносится и называется")
    func takenAbbreviationIsNamed() {
        let existing = [Snippet(content: "Something else", triggers: ["omw"])]
        let plan = TextReplacementImport.plan([Item(shortcut: "omw", phrase: "On my way!")], existing: existing)
        #expect(plan.toAdd.isEmpty)
        #expect(plan.skipped == [.init(item: Item(shortcut: "omw", phrase: "On my way!"), reason: .taken)])
    }

    @Test("Перекрытие с существующим сокращением запрещено, как в редакторе")
    func overlapWithExistingIsRefused() {
        let existing = [Snippet(content: "address", triggers: ["addr"])]
        let plan = TextReplacementImport.plan([Item(shortcut: "address", phrase: "Lenina st., 1")], existing: existing)
        #expect(plan.toAdd.isEmpty)
        #expect(plan.skipped.first?.reason == .overlaps("addr"))
        // The same rule as the editor's validator — one rule, not two.
        #expect(!SnippetSearch.triggerIsAllowed("address", existing: existing, excluding: nil))
    }

    @Test("Две системные замены, перекрывающие друг друга, вместе не проходят")
    func overlapInsideTheBatchIsRefused() {
        let plan = TextReplacementImport.plan([Item(shortcut: "om", phrase: "Ом"),
                                               Item(shortcut: "omw", phrase: "On my way!")], existing: [])
        #expect(plan.toAdd == [Item(shortcut: "om", phrase: "Ом")])
        #expect(plan.skipped.first?.reason == .overlaps("om"))
    }

    @Test("Один знак и пробел в сокращении — не сработают, поэтому не переносятся")
    func invalidAbbreviationsAreRefused() {
        let plan = TextReplacementImport.plan([Item(shortcut: "x", phrase: "крестик"),
                                               Item(shortcut: "на днях", phrase: "скоро")], existing: [])
        #expect(plan.toAdd.isEmpty)
        #expect(plan.skipped.map(\.reason) == [.tooShort, .hasSpace])
    }

    @Test("Тот же текст под другим сокращением — отдельная замена, переносится")
    func sameTextOtherAbbreviationIsImported() {
        let existing = [Snippet(content: "On my way!", triggers: ["@@omw"])]
        let plan = TextReplacementImport.plan([Item(shortcut: "omw", phrase: "On my way!")], existing: existing)
        #expect(plan.toAdd == [Item(shortcut: "omw", phrase: "On my way!")])
    }
}
