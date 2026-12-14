import Foundation
import Testing
@testable import KeylyLogic

/// The Anthropic answer is pasted over the user's own text (typo fixing) — so the parser must
/// return a text only when it is whole, and an error otherwise. Every `stop_reason` is pinned here.
struct AnthropicClientTests {

    private func body(stop: String?, blocks: [[String: Any]]) -> Data {
        var json: [String: Any] = ["type": "message", "role": "assistant", "content": blocks]
        if let stop { json["stop_reason"] = stop }
        return try! JSONSerialization.data(withJSONObject: json)
    }

    private func text(_ value: String) -> [String: Any] { ["type": "text", "text": value] }

    // MARK: - Parsing

    @Test("Нормальный конец ответа — текст отдаётся")
    func endTurnReturnsText() throws {
        #expect(try AnthropicClient.parse(body(stop: "end_turn", blocks: [text("Привет, мир.")])) == "Привет, мир.")
    }

    @Test("Склеиваются только текстовые блоки — пустой блок размышлений не ломает ответ")
    func onlyTextBlocksAreJoined() throws {
        let data = body(stop: "end_turn", blocks: [
            ["type": "thinking", "thinking": "", "signature": "x"],
            text("Первая часть. "),
            text("Вторая часть."),
        ])
        #expect(try AnthropicClient.parse(data) == "Первая часть. Вторая часть.")
    }

    @Test("Остановка по стоп-последовательности — тоже целый ответ")
    func stopSequenceIsWhole() throws {
        #expect(try AnthropicClient.parse(body(stop: "stop_sequence", blocks: [text("ок")])) == "ок")
    }

    /// The worst outcome: half an answer pasted over the user's whole text.
    @Test("Обрезанный по лимиту ответ — ошибка, текст не отдаётся")
    func maxTokensIsTruncated() {
        #expect(throws: AnthropicError.truncated) {
            try AnthropicClient.parse(body(stop: "max_tokens", blocks: [text("Половина отв")]))
        }
        #expect(throws: AnthropicError.truncated) {
            try AnthropicClient.parse(body(stop: "model_context_window_exceeded", blocks: [text("…")]))
        }
    }

    @Test("Отказ модели — ошибка, даже если в ответе есть текст")
    func refusalIsError() {
        #expect(throws: AnthropicError.refused) {
            try AnthropicClient.parse(body(stop: "refusal", blocks: [text("Я не могу помочь с этим.")]))
        }
    }

    @Test("Пустой ответ и ответ из одних пробелов — ошибка")
    func emptyIsError() {
        #expect(throws: AnthropicError.empty) {
            try AnthropicClient.parse(body(stop: "end_turn", blocks: []))
        }
        #expect(throws: AnthropicError.empty) {
            try AnthropicClient.parse(body(stop: "end_turn", blocks: [text("  \n ")]))
        }
        #expect(throws: AnthropicError.empty) {
            try AnthropicClient.parse(body(stop: "end_turn", blocks: [["type": "thinking", "thinking": ""]]))
        }
    }

    @Test("Незнакомая причина остановки — тексту не доверяем")
    func unknownStopIsError() {
        #expect(throws: AnthropicError.unexpectedStop("pause_turn")) {
            try AnthropicClient.parse(body(stop: "pause_turn", blocks: [text("частично")]))
        }
    }

    @Test("Не ответ Messages API и ответ без причины остановки — ошибка")
    func malformedIsError() {
        #expect(throws: AnthropicError.malformed) {
            try AnthropicClient.parse(Data("not json".utf8))
        }
        #expect(throws: AnthropicError.malformed) {
            try AnthropicClient.parse(body(stop: nil, blocks: [text("текст")]))
        }
    }

    // MARK: - Request

    private func requestJSON(_ request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: body)
        return try #require(object as? [String: Any])
    }

    @Test("Запрос: адрес, заголовки версии и ключа, ключ не в адресе")
    func requestHeaders() throws {
        let request = try AnthropicClient.request(model: "claude-haiku-5-5", system: "sys",
                                                  userText: "u", apiKey: "sk-ant-test-key")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant-test-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
        let address = request.url?.absoluteString ?? ""
        #expect(!address.contains("sk-ant-test-key"), "ключ попал в адрес: \(address)")
    }

    /// This API version answers 400 to `temperature` / `top_p` / `top_k`; `thinking` is not needed
    /// for an edit. The system prompt goes in its own field — the boundary between instruction and data.
    @Test("Тело: system отдельным полем, effort low, 16000 токенов, без temperature и thinking")
    func requestBody() throws {
        let json = try requestJSON(try AnthropicClient.request(model: "claude-sonnet-5-5", system: "Исправь опечатки",
                                                               userText: "превет", apiKey: "k"))
        #expect(json["model"] as? String == "claude-sonnet-5-5")
        #expect(json["max_tokens"] as? Int == 16000)
        #expect(json["system"] as? String == "Исправь опечатки")
        #expect((json["output_config"] as? [String: Any])?["effort"] as? String == "low")
        let messages = try #require(json["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        #expect(messages.first?["role"] as? String == "user")
        #expect(messages.first?["content"] as? String == "превет")
        for forbidden in ["temperature", "top_p", "top_k", "thinking"] {
            #expect(json[forbidden] == nil, "\(forbidden) в теле запроса — API вернёт 400")
        }
    }

    @Test("Проверка ключа — короткий запрос к модели, без системного промпта")
    func validationRequestIsShort() throws {
        let json = try requestJSON(try AnthropicClient.request(model: "claude-haiku-5-5", system: nil,
                                                               userText: "ping", apiKey: "k", maxTokens: 16))
        #expect(json["max_tokens"] as? Int == 16)
        #expect(json["system"] == nil)
    }

    // MARK: - Errors

    @Test("Денежные отказы Anthropic узнаются по телу ответа — четыре причины, у каждой своя")
    func recognisesBillingProblems() {
        let noCredit = #"{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API. Please go to Plans & Billing to upgrade or purchase credits."}}"#
        #expect(AnthropicClient.billingProblem(noCredit) == .noCredit)
        // 402 billing_error (documented in the API errors reference).
        let billing = #"{"type":"error","error":{"type":"billing_error","message":"There is an issue with your billing."}}"#
        #expect(AnthropicClient.billingProblem(billing) == .billing)
        // The tier's monthly cap (set by Anthropic): 429 with an error_code.
        let tier = #"{"type":"error","error":{"type":"rate_limit_error","message":"You have reached your API usage limits: your organization has crossed its monthly API usage threshold, set based on your organization's API tier. You will regain access on 2027-01-01 at 00:00 UTC.","details":{"error_code":"enforced_spend_limit_reached"}}}"#
        #expect(AnthropicClient.billingProblem(tier) == .tierCap)
        // A limit the user set in the Console: 400, told only by the message (org or workspace).
        let own = #"{"type":"error","error":{"type":"invalid_request_error","message":"You have reached your specified API usage limits. You will regain access on 2027-01-01."}}"#
        #expect(AnthropicClient.billingProblem(own) == .spendLimit)
        let ownWorkspace = #"{"type":"error","error":{"type":"invalid_request_error","message":"You have reached your specified workspace API usage limits. You will regain access on 2027-01-01."}}"#
        #expect(AnthropicClient.billingProblem(ownWorkspace) == .spendLimit)
        // Not money: a bad key and an ordinary rate limit stay what they are.
        #expect(AnthropicClient.billingProblem(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#) == nil)
        #expect(AnthropicClient.billingProblem(#"{"type":"error","error":{"type":"rate_limit_error","message":"Number of request tokens has exceeded your per-minute rate limit"}}"#) == nil)
    }

    @Test("Anthropic не допускается в распознавание речи")
    func anthropicCannotTranscribe() {
        #expect(!APIProvider.anthropic.canTranscribe)
        #expect(APIProvider.openai.canTranscribe)
        #expect(APIProvider.gemini.canTranscribe)
        #expect(APIProvider.transcribing == [.openai, .gemini])
        #expect(APIProvider.anthropic.defaultModel == "claude-haiku-5-5")
    }
}
