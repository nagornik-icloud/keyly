import Foundation

/// The ONE place where a text request picks its provider.
///
/// The same `switch provider` used to live in three services (typo fixing, transcript processing,
/// custom modules); a third provider would have meant a third copy in each, and a missed branch
/// in one of them sends a key to the wrong API (it happened: a Gemini key went to api.openai.com).
/// The services keep their prompts and result guards; only the route is decided here.
enum LLMCompletion {

    /// `temperature` reaches only providers that accept it: OpenAI clamps it per model itself,
    /// Gemini's text call has no such parameter here, and Anthropic's current API version rejects
    /// it outright with a 400.
    static func complete(provider: APIProvider, systemPrompt: String, userText: String,
                         model: String, apiKey: String, temperature: Double? = nil) async throws -> String {
        try provider.ensureKeyBelongs(apiKey)
        switch provider {
        case .openai:
            return try await OpenAIClient.complete(systemPrompt: systemPrompt, userText: userText,
                                                   model: model, apiKey: apiKey,
                                                   temperature: temperature)
        case .gemini:
            // This Gemini client has no separate system role — instruction and text are
            // concatenated. That makes the fences (`PromptGuardrails`) the ONLY boundary between
            // them on this route.
            return try await GeminiClient.complete(prompt: systemPrompt + "\n" + userText,
                                                   model: model, apiKey: apiKey)
        case .anthropic:
            return try await AnthropicClient.complete(systemPrompt: systemPrompt, userText: userText,
                                                      model: model, apiKey: apiKey)
        }
    }
}
