import Foundation
import Testing
@testable import KeylyLogic

/// Chips in the snippet editor put their token at the caret, not at the end of the text.
struct SnippetPlaceholderInsertionTests {

    private func index(_ offset: Int, in text: String) -> String.Index {
        text.index(text.startIndex, offsetBy: offset)
    }

    @Test("Токен встаёт в позицию курсора, курсор — сразу за токеном")
    func insertsAtCaret() {
        let text = "Привет, !"
        let caret = index(8, in: text)
        let result = SnippetPlaceholders.inserting("{курсор}", into: text, at: caret..<caret)
        #expect(result.text == "Привет, {курсор}!")
        #expect(result.text[result.caret...] == "!")
    }

    @Test("Выделение заменяется токеном")
    func replacesSelection() {
        let text = "Дата: XX.XX"
        let result = SnippetPlaceholders.inserting("{date}", into: text,
                                                   at: index(6, in: text)..<text.endIndex)
        #expect(result.text == "Дата: {date}")
        #expect(result.caret == result.text.endIndex)
    }

    @Test("Курсора ещё нет — в конец, как раньше")
    func appendsWithoutCaret() {
        let result = SnippetPlaceholders.inserting("{time}", into: "Сейчас ", at: nil)
        #expect(result.text == "Сейчас {time}")
        #expect(result.caret == result.text.endIndex)
    }

    @Test("Устаревшее выделение за концом текста не роняет, а дописывает в конец")
    func staleSelectionFallsBackToEnd() {
        let longer = "длинный старый текст"
        let stale = index(10, in: longer)..<longer.endIndex
        let result = SnippetPlaceholders.inserting("{буфер}", into: "коротко", at: stale)
        #expect(result.text == "коротко{буфер}")
    }

    @Test("Эмодзи перед курсором не сдвигают позицию: счёт по UTF-16, как у поля")
    func caretSurvivesMultiUnitCharacters() {
        let text = "👍🏽 ок"
        let caret = index(2, in: text)   // after the emoji and the space
        let first = SnippetPlaceholders.inserting("{дата}", into: text, at: caret..<caret)
        #expect(first.text == "👍🏽 {дата}ок")
        // A second chip right away lands after the first, not inside it.
        let second = SnippetPlaceholders.inserting("{время}", into: first.text, at: first.caret..<first.caret)
        #expect(second.text == "👍🏽 {дата}{время}ок")
    }
}
