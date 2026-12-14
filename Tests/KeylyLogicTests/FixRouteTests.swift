import Foundation
import Testing
@testable import KeylyLogic

/// Where a click on an error toast leads.
///
/// Every click used to open Settings on the key list, whatever the reason: a model is chosen on the
/// module's screen, and a network failure is fixed nowhere in Keyly.
@Suite("Error toast: failure → place of the fix")
struct FixRouteTests {

    private let module = UUID()

    private func http(_ code: Int, _ body: String = "", domain: String = "OpenAI") -> NSError {
        NSError(domain: domain, code: code, userInfo: [NSLocalizedDescriptionKey: body])
    }

    // MARK: - Classification (the same one the toast text uses)

    @Test("Ответы провайдеров разбираются в причину")
    func classify() {
        #expect(LLMFailure.classify(http(404, #"{"error":{"code":"model_not_found","message":"x"}}"#),
                                    provider: .openai) == .badModel)
        #expect(LLMFailure.classify(http(404), provider: .gemini) == .modelUnavailable)
        #expect(LLMFailure.classify(http(401), provider: .openai) == .badKey)
        #expect(LLMFailure.classify(http(403), provider: .gemini) == .noModelAccess)
        #expect(LLMFailure.classify(http(429, #"{"error":{"code":"insufficient_quota"}}"#),
                                    provider: .openai) == .providerQuota)
        #expect(LLMFailure.classify(http(503), provider: .openai) == .outage)
        #expect(LLMFailure.classify(URLError(.notConnectedToInternet), provider: .openai) == .offline)
        #expect(LLMFailure.classify(URLError(.timedOut), provider: .gemini) == .timeout)
        #expect(LLMFailure.classify(APIKeyError.missingKey, provider: .openai) == .missingKey)
        #expect(LLMFailure.classify(AnthropicError.refused, provider: .anthropic) == .refused)
        #expect(LLMFailure.classify(OpenAIError.emptyResponse, provider: .openai) == .emptyAnswer)
    }

    @Test("Денежный отказ Anthropic — своя причина, а не «слишком много запросов»")
    func anthropicMoney() {
        let tier = http(429, #"{"type":"error","error":{"type":"rate_limit_error","message":"You have reached your specified API usage limits."}}"#,
                        domain: "Anthropic")
        #expect(LLMFailure.classify(tier, provider: .anthropic) == .spendLimit)
    }

    // MARK: - Route

    @Test("Ключ и модель чинятся на экране модуля — того, чья это ошибка")
    func keyAndModelGoToTheFeature() {
        for failure in [LLMFailure.badModel, .modelUnavailable, .noModelAccess, .badKey, .badParams,
                        .missingKey, .otherProvider("Anthropic"), .emptyAnswer, .refused, .truncated, .generic] {
            #expect(FixRoute.place(for: failure, context: .errorFix) == .feature(.errorFix))
            #expect(FixRoute.place(for: failure, context: .customModule(module)) == .feature(.customModule(module)))
        }
    }

    @Test("Сеть, сбой провайдера и деньги на счёте — без перехода: в Keyly это не чинится")
    func networkAndMoneyGoNowhere() {
        for failure in [LLMFailure.offline, .timeout, .network, .outage, .rateLimited, .providerQuota,
                        .noCredit, .billing, .spendLimit, .tierCap] {
            #expect(FixRoute.place(for: failure, context: .errorFix) == .nowhere)
        }
    }

    @Test("Маршрут по ошибке: разбор и место в одном вызове")
    func fromError() {
        #expect(FixRoute.place(for: http(404, #"{"error":{"code":"model_not_found"}}"#), provider: .openai,
                               context: .customModule(module)) == .feature(.customModule(module)))
        #expect(FixRoute.place(for: URLError(.networkConnectionLost), provider: .openai,
                               context: .errorFix) == .nowhere)
    }
}
