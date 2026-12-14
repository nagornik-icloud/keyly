import Testing
@testable import KeylyLogic

/// A typo fix must not end with a period the person never typed (gpt-6-luna added one in 5 of 5
/// real requests on 13.12.2026 despite the prompt).
struct TrailingPeriodTests {

    @Test("Точки не было — добавленная моделью точка уходит")
    func addedPeriodIsRemoved() {
        #expect(TrailingPeriod.matching("Привет, как дела. Давно не виделись.",
                                        input: "привет как дела давно не виделись") == "Привет, как дела. Давно не виделись")
        #expect(TrailingPeriod.matching("Let me know if it's OK.", input: "let me know if its ok  ") == "Let me know if it's OK")
    }

    @Test("Точка или другой знак в конце был — ответ не трогаем",
          arguments: ["увидимся завтра.", "увидимся завтра!", "увидимся завтра?", "увидимся завтра…", "список:"])
    func existingTerminatorKept(input: String) {
        #expect(TrailingPeriod.matching("Увидимся завтра.", input: input) == "Увидимся завтра.")
    }

    @Test("Многоточие и другие знаки модели остаются")
    func ellipsisAndOtherMarksStay() {
        #expect(TrailingPeriod.matching("Ну и ладно...", input: "ну и ладно") == "Ну и ладно...")
        #expect(TrailingPeriod.matching("Может, встретимся на выходных?", input: "может встретимся на выходных")
                == "Может, встретимся на выходных?")
        #expect(TrailingPeriod.matching("Без точки", input: "без точки") == "Без точки")
    }
}
