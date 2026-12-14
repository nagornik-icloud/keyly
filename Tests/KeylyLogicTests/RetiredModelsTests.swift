import Testing
@testable import KeylyLogic

/// A model the provider has shut down: a saved choice of it reads as that provider's default,
/// any other model passes through untouched.
struct RetiredModelsTests {

    @Test func shutDownModelReadsAsProviderDefault() {
        #expect(RetiredModels.usable("gpt-4.1-nano", provider: .openai) == APIProvider.openai.defaultModel)
        #expect(RetiredModels.usable("gpt-4.1-nano", provider: .openai) == "gpt-6-luna")
    }

    /// gpt-4.1-mini was Keyly's default, so nearly every OpenAI user has it saved; OpenAI shuts it
    /// down on 14.01.2027 and gpt-5* already answer 404. Gemini ids go to the Gemini default.
    @Test func savedOldDefaultAndShutDownModelsMoveToTheNewDefault() {
        for model in ["gpt-4.1-mini", "gpt-4o-mini", "gpt-4.1", "gpt-4o", "gpt-5-nano"] {
            #expect(RetiredModels.usable(model, provider: .openai) == "gpt-6-luna", "\(model)")
        }
        #expect(RetiredModels.usable("gemini-3-pro-preview", provider: .gemini) == APIProvider.gemini.defaultModel)
    }

    /// Someone who picked a larger model keeps a larger one, at a similar price — not the lightest.
    @Test func largerShutDownModelsMoveToTheLargerModel() {
        for model in ["gpt-5", "gpt-5-mini", "gpt-5.1"] {
            #expect(RetiredModels.usable(model, provider: .openai) == "gpt-6.1-terra", "\(model)")
        }
    }

    /// A replacement that is itself retired or unknown would fail on every call.
    @Test func everyReplacementIsLiveAndPriced() {
        for (old, new) in RetiredModels.replacements {
            #expect(RetiredModels.ids.contains(old), "\(old)")
            #expect(!RetiredModels.ids.contains(new), "\(new)")
            #expect(ModelPricing.perCall(for: new) != nil, "\(new)")
        }
    }

    @Test func liveModelsPassThrough() {
        for (model, provider) in [("gpt-6-luna", APIProvider.openai), ("gpt-6.1-terra", .openai), ("gpt-5.5", .openai),
                                  ("gemini-flash-latest", .gemini), ("claude-haiku-5-5", .anthropic)] {
            #expect(RetiredModels.usable(model, provider: provider) == model, "\(model)")
        }
    }

    /// A default that is itself retired would be swapped for itself and fail on every call.
    @Test func noDefaultIsRetired() {
        for provider in APIProvider.allCases {
            #expect(!RetiredModels.ids.contains(provider.defaultModel), "\(provider)")
        }
    }

    /// A shut-down model has no price caption to show any more.
    @Test func shutDownModelHasNoPrice() {
        for model in RetiredModels.ids {
            #expect(ModelPricing.perCall(for: model) == nil, "\(model)")
        }
    }
}
