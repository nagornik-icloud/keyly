import Testing
@testable import KeylyLogic

/// Which knobs an OpenAI request carries per model. Checked against real requests on 13.12.2026:
/// gpt-6-luna without `reasoning_effort: "none"` answers 400 to `temperature: 0`.
struct OpenAIModelQuirksTests {

    @Test("Модели из списка Keyly — без рассуждения и с температурой")
    func offeredModelsSwitchReasoningOff() {
        for model in ["gpt-6-luna", "gpt-6.1-terra", "gpt-5.5"] {
            #expect(OpenAIModelQuirks.reasoningEffort(model: model) == "none", "\(model)")
            #expect(OpenAIModelQuirks.acceptsTemperature(model: model), "\(model)")
        }
    }

    @Test("Рассуждающая модель вне списка — без температуры, рассуждение не трогаем")
    func otherReasoningModelsGetNoTemperature() {
        for model in ["gpt-6.2-sol", "gpt-5.1", "gpt-6-astra"] {
            #expect(OpenAIModelQuirks.reasoningEffort(model: model) == nil, "\(model)")
            #expect(!OpenAIModelQuirks.acceptsTemperature(model: model), "\(model)")
        }
    }

    @Test("Не рассуждающая модель — температура как раньше")
    func plainModelsKeepTemperature() {
        #expect(OpenAIModelQuirks.reasoningEffort(model: "gpt-4.1-mini") == nil)
        #expect(OpenAIModelQuirks.acceptsTemperature(model: "gpt-4.1-mini"))
    }

    @Test("Модель по умолчанию — из списка без рассуждения")
    func defaultIsFast() {
        #expect(OpenAIModelQuirks.reasoningOff.contains(APIProvider.openai.defaultModel))
    }
}
