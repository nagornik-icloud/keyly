import Testing
@testable import KeylyLogic

/// Live dictation when the cursor leaves the field: the person dictates into a field, then goes to
/// another screen and leaves that field. Before, the words went
/// into the new focus and the final replacement erased someone else's text with backspaces.
struct LiveTypingLedgerTests {

    @Test("В исходном поле куски печатаются, первый пробел шёпота срезается")
    func typesWhileInField() {
        var ledger = LiveTypingLedger()
        #expect(ledger.accept(" Привет", stillInStartField: true) == .type("Привет"))
        #expect(ledger.accept(", мир", stillInStartField: true) == .type(", мир"))
        #expect(ledger.typed == "Привет, мир")
        #expect(ledger.mayEditField)
    }

    @Test("Курсор ушёл — больше ничего не печатается, поле больше не трогаем, речь не теряется")
    func stopsTypingAfterFocusLeft() {
        var ledger = LiveTypingLedger()
        _ = ledger.accept(" Первая часть.", stillInStartField: true)
        #expect(ledger.accept(" Вторая", stillInStartField: false) == .focusJustLeft)
        // Even if focus comes back, the dictation does not resume typing: the caret may be elsewhere.
        #expect(ledger.accept(" часть.", stillInStartField: true) == .skip)
        #expect(ledger.typed == "Первая часть.", "в поле только то, что туда реально напечатано")
        #expect(ledger.fullText == "Первая часть. Вторая часть.", "в буфер уходит вся диктовка")
        #expect(!ledger.mayEditField, "иначе стирание уйдёт в чужое поле")
    }

    @Test("Ушёл до первого слова — в поле ничего, вся речь в буфер")
    func leftBeforeFirstWord() {
        var ledger = LiveTypingLedger()
        #expect(ledger.accept(" Текст", stillInStartField: false) == .focusJustLeft)
        #expect(ledger.typed.isEmpty)
        #expect(ledger.fullText == "Текст")
    }

    @Test("Пустые куски ничего не меняют и не считаются уходом")
    func emptyPieces() {
        var ledger = LiveTypingLedger()
        #expect(ledger.accept("  ", stillInStartField: false) == .skip)
        #expect(ledger.mayEditField)
        #expect(ledger.fullText.isEmpty)
    }
}
