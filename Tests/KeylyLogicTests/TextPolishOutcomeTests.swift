import Testing
@testable import KeylyLogic

/// What dictation inserts and what the voice try-out explains are two readings of ONE outcome.
/// Dictation must keep inserting exactly what it inserted before the split (processed text or the
/// person's own), and the try-out must name a reason only when processing was asked for and
/// didn't happen.
@Suite("TextPolishOutcome — текст и причина")
struct TextPolishOutcomeTests {

    private let original = "  привет как дела  "

    @Test("Обработано — отдаётся обработанный текст, причины нет")
    func polishedGivesProcessedText() {
        let outcome = TextPolishOutcome.polished("Привет, как дела?")
        #expect(outcome.text(original: original) == "Привет, как дела?")
        #expect(outcome.shortfall == nil)
    }

    @Test("Обработка не просилась («Как сказал», пустой текст) — исходник без пояснения")
    func notRequestedKeepsOriginalSilently() {
        #expect(TextPolishOutcome.notRequested.text(original: original) == original)
        #expect(TextPolishOutcome.notRequested.shortfall == nil)
    }

    @Test("Любая неудача отдаёт ИСХОДНИК байт-в-байт — как раньше отдавал apply",
          arguments: [TextPolishOutcome.needsKey, .failed, .emptyAnswer, .answered])
    func everyFailureKeepsOriginalVerbatim(outcome: TextPolishOutcome) {
        #expect(outcome.text(original: original) == original)
    }

    @Test("Нет ключа, неудача и «модель ответила» — три разные причины")
    func reasonsAreDistinct() {
        #expect(TextPolishOutcome.needsKey.shortfall == .noKey)
        #expect(TextPolishOutcome.failed.shortfall == .failed)
        #expect(TextPolishOutcome.answered.shortfall == .answered)
    }

    @Test("Пустой ответ модели для пробы — тоже «не удалось», а не молчание")
    func emptyAnswerIsAFailureForTheTryOut() {
        #expect(TextPolishOutcome.emptyAnswer.shortfall == .failed)
    }
}
