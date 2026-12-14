import Foundation

/// Anthropic Messages API (Claude) — text only: Anthropic has no speech recognition.
///
/// Request shape verified with live calls (`anthropic-version: 2026-10-21`):
/// - the system prompt goes in its own `system` field, not glued in front of the user's text as
///   with Gemini — a real boundary between instruction and data, the main defence against "the
///   model answered the text instead of editing it";
/// - NO `temperature` / `top_p` / `top_k`: this API version rejects them with a 400, so sending
///   the `temperature: 0` other providers get would break every request;
/// - NO `thinking`: an edit doesn't need it, and `output_config.effort: "low"` keeps typo fixing fast.
///
/// The response is parsed by a pure function (`parse`) — tested without a network.
enum AnthropicClient {

    static let messagesURL = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    /// The answer ceiling. An edit is never this long; the ceiling only guards against a runaway
    /// answer. Hitting it is an error (`truncated`), never a partial text pasted over the user's.
    static let maxTokens = 16000

    // MARK: - Request

    /// One builder for both the real call and the key check, so they can't drift apart.
    static func request(model: String, system: String?, userText: String, apiKey: String,
                        maxTokens: Int = maxTokens, effort: String? = "low") throws -> URLRequest {
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "messages": [["role": "user", "content": userText]],
        ]
        if let system, !system.isEmpty { body["system"] = system }
        if let effort { body["output_config"] = ["effort": effort] }

        var request = URLRequest(url: messagesURL)
        request.httpMethod = "POST"
        // The key goes in a header, never in the URL: URLs end up in proxy logs and error texts.
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: - Text completion

    static func complete(systemPrompt: String, userText: String, model: String,
                         apiKey: String) async throws -> String {
        let request = try request(model: model, system: systemPrompt, userText: userText, apiKey: apiKey)
        let (data, response) = try await LLMSession.shared.data(for: request)
        try validateHTTP(response, data: data, domain: "Anthropic")
        return try parse(data)
    }

    // MARK: - Response

    /// Text of a successful answer, or an error — never a doubtful text.
    ///
    /// - only `type == "text"` blocks are joined: thinking blocks with an empty text also come back
    ///   in `content`, and taking "the first block" would return an empty string;
    /// - `stop_reason` decides whether the text is whole. `max_tokens` (and an exhausted context
    ///   window) means the answer was CUT OFF: pasting it would replace the user's text with half
    ///   of it. `refusal` means the model declined. Only a normal end is accepted;
    /// - an empty text is a failure, not "the text turned out empty".
    static func parse(_ data: Data) throws -> String {
        struct Response: Decodable {
            struct Block: Decodable {
                let type: String
                let text: String?
            }
            let content: [Block]?
            let stop_reason: String?
        }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw AnthropicError.malformed
        }
        switch decoded.stop_reason {
        case "end_turn", "stop_sequence":
            break
        case nil:
            // A finished (non-streamed) answer always names its stop reason.
            throw AnthropicError.malformed
        case "max_tokens", "model_context_window_exceeded":
            throw AnthropicError.truncated
        case "refusal":
            throw AnthropicError.refused
        case let other?:
            throw AnthropicError.unexpectedStop(other)
        }
        let text = (decoded.content ?? [])
            .filter { $0.type == "text" }
            .compactMap(\.text)
            .joined()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AnthropicError.empty
        }
        return text
    }

    /// A refusal on MONEY grounds — the key itself is fine, and "rejected" would send the user to
    /// replace a valid key. Four causes, each with its own fix (`billing_error` and both spend limits are
    /// documented; the "credit balance" wording comes from real error reports, not the docs):
    /// - `noCredit`: 400 `invalid_request_error` "Your credit balance is too low…" — the API is billed
    ///   separately from a Claude plan, so a fresh key with no credit (and no linked Max/Ultra/Team
    ///   monthly credits) hits this first;
    /// - `billing`: 402 `billing_error` — a problem with the payment details;
    /// - `spendLimit`: a spend limit the user set in the Console — 400 "You have reached your
    ///   specified (workspace) API usage limits"; raised or removed there;
    /// - `tierCap`: the monthly spend cap of the organization's API TIER, set by Anthropic — 429
    ///   `enforced_spend_limit_reached`; access returns on the 1st, or after "Request tier increase".
    /// (Anthropic docs: API errors; Rate limits → Spend limits — checked December 2026.)
    /// One recogniser for the key check and for the error toast; it reads the body, so it runs
    /// BEFORE the status codes (a 429 spend cap is not "too many requests"). Anthropic answers only:
    /// another provider's "credit balance" must not get a hint about Claude credits.
    enum BillingProblem: Equatable { case noCredit, billing, spendLimit, tierCap }

    static func billingProblem(_ body: String) -> BillingProblem? {
        let lower = body.lowercased()
        if lower.contains("credit balance") { return .noCredit }
        if lower.contains("billing_error") { return .billing }
        if lower.contains("specified api usage limit") || lower.contains("specified workspace api usage limit") {
            return .spendLimit
        }
        if lower.contains("enforced_spend_limit_reached") || lower.contains("api usage limit") { return .tierCap }
        return nil
    }

    // MARK: - Private

    private static func validateHTTP(_ response: URLResponse, data: Data, domain: String) throws {
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: domain, code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Invalid server response"])
        }
        guard (200...299).contains(http.statusCode) else {
            // The body is kept whole: `LLMFailure.classify` reads `error.type` from it
            // (`authentication_error`, `rate_limit_error`, "credit balance is too low"…).
            let body = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: domain, code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: body])
        }
    }
}

/// Why an Anthropic answer was not used. Each one leaves the user's text untouched.
enum AnthropicError: Error, Equatable {
    /// `stop_reason == "max_tokens"`: the answer was cut off.
    case truncated
    /// `stop_reason == "refusal"`: the model declined.
    case refused
    /// No text in the answer.
    case empty
    /// The body is not a Messages API answer.
    case malformed
    /// A stop reason this client doesn't know; its text is not trusted.
    case unexpectedStop(String)
}
