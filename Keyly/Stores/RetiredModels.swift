import Foundation

/// Models a provider has shut down, or will shut down within months of this release and no longer
/// offered in Keyly. A choice saved before the shutdown would fail on every call, so it reads as the
/// provider's default model instead; the stored value is overwritten as soon as the person picks a
/// model again. gpt-4.1-mini was Keyly's own default, so nearly every OpenAI user has it saved.
///
/// Model ids are unique across providers, so one set serves all three.
enum RetiredModels {

    static let ids: Set<String> = [
        // OpenAI, https://developers.openai.com/api/docs/deprecations: shut down 23.10.2026
        // (gpt-4.1-nano) and 11.12.2026 (gpt-5, gpt-5-mini, gpt-5-nano — 404 on 13.12.2026);
        // shutting down 14.01.2027 (gpt-4.1, gpt-4.1-mini, gpt-4o, gpt-4o-mini) and 01.04.2027 (gpt-5.1).
        "gpt-4.1-nano", "gpt-5", "gpt-5-mini", "gpt-5-nano",
        "gpt-4.1", "gpt-4.1-mini", "gpt-4o", "gpt-4o-mini", "gpt-5.1",
        // Gemini, removed from Keyly's list earlier (see `OnboardingView+APIKeys`): shut down
        // (gemini-3-pro-preview, gemini-3.1-flash-lite-preview) or never existed (gemini-3.1-flash).
        "gemini-3-pro-preview", "gemini-3.1-flash-lite-preview", "gemini-3.1-flash",
    ]

    /// Larger models go to the larger model Keyly offers, not to the lightest default: someone who
    /// picked gpt-5.1 picked quality. OpenAI names gpt-6.1-terra for gpt-5-mini and gpt-6.2-sol
    /// (not offered in Keyly) for gpt-5 and gpt-5.1; terra is the one close to their price
    /// ($1 / $5 per 1M against gpt-5.1's $1.25 / $10), gpt-5.5 would cost four times more.
    static let replacements: [String: String] = [
        "gpt-5": "gpt-6.1-terra", "gpt-5-mini": "gpt-6.1-terra", "gpt-5.1": "gpt-6.1-terra",
    ]

    /// The model to call for a saved choice: the same one unless the provider has shut it down.
    static func usable(_ model: String, provider: APIProvider) -> String {
        guard ids.contains(model) else { return model }
        return replacements[model] ?? provider.defaultModel
    }
}
