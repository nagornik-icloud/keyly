import Testing
@testable import KeylyLogic

/// What the "Add API key" sheet promises about each provider (`APIKeyProviderGuide`): the list of
/// what a key can do and the price line of the default models. A wrong ✓ sends a newcomer to the
/// provider that leaves half the features silent; a made-up price is worse than none.
struct ProviderGuideTests {

    @Test("OpenAI — всё, включая «Печатать на лету»")
    func openAIDoesEverything() {
        for ability in APIProvider.Ability.allCases {
            #expect(APIProvider.openai.can(ability), "OpenAI без \(ability)")
        }
    }

    @Test("Gemini распознаёт речь, но «Печатать на лету» — только OpenAI")
    func geminiHasNoLiveTyping() {
        #expect(APIProvider.gemini.can(.recognition))
        #expect(!APIProvider.gemini.can(.typeWhileSpeaking))
        #expect(APIProvider.gemini.can(.typoCorrection))
        #expect(APIProvider.gemini.can(.customModules))
        #expect(APIProvider.gemini.can(.voiceProcessing))
    }

    @Test("Claude — текст и обработка голоса, речь не распознаёт")
    func claudeHasNoSpeech() {
        #expect(!APIProvider.anthropic.can(.recognition))
        #expect(!APIProvider.anthropic.can(.typeWhileSpeaking))
        #expect(APIProvider.anthropic.can(.typoCorrection))
        #expect(APIProvider.anthropic.can(.customModules))
        #expect(APIProvider.anthropic.can(.voiceProcessing))
    }

    /// The sheet's ✓ for recognition is the same rule the recognition row enforces.
    @Test("Распознавание в листе — то же правило, что у ряда распознавания")
    func recognitionMatchesTheRecognitionRow() {
        for provider in APIProvider.allCases {
            #expect(provider.can(.recognition) == APIProvider.transcribing.contains(provider))
        }
    }

    /// gpt-6-luna $0.10 / $0.50 per 1M × 500 + 500 tokens = $0.0003; gpt-transcribe
    /// $0.0045 per minute (`ModelPricing`, prices with their source and date).
    @Test("Цена моделей OpenAI по умолчанию: страница текста и минута речи")
    func openAIDefaultsPrice() {
        let price = ModelPricing.defaultsPrice(textModel: APIProvider.openai.defaultModel,
                                               recognitionModel: "gpt-transcribe")
        #expect(price == .init(perCall: "$0.0003", perMinute: "$0.0045"))
        #expect(price.isKnown)
    }

    @Test("Claude: цена текста есть, минуты речи нет — он не распознаёт")
    func claudeDefaultsPrice() {
        let price = ModelPricing.defaultsPrice(textModel: APIProvider.anthropic.defaultModel,
                                               recognitionModel: nil)
        #expect(price == .init(perCall: "$0.0003", perMinute: nil))
    }

    /// The default Gemini model is a `-latest` alias whose model Google doesn't publish: no number.
    @Test("Gemini по умолчанию — без числа, а не с выдуманным")
    func geminiDefaultsHaveNoPrice() {
        let model = APIProvider.gemini.defaultModel
        let price = ModelPricing.defaultsPrice(textModel: model, recognitionModel: model)
        #expect(!price.isKnown)
    }

    @Test("У каждого провайдера сказано, как платить")
    func everyProviderSaysHowToPay() {
        let keys = Set(APIProvider.allCases.map(\.paymentLocKey))
        #expect(keys.count == APIProvider.allCases.count)
    }
}
