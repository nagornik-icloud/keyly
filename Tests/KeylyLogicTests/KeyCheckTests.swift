import Foundation
import Testing
@testable import KeylyLogic

/// "Check" on the key list: which models it asks about and how their answers become one verdict.
///
/// The check used to ask only the provider's default model, so "ok" said nothing about the model a
/// module actually sends, and "wrong model" could not be fixed by picking another one. The network
/// is not touched here: what is tested is the choice of models and the reading of the answers.
@Suite("Key check: models and verdict")
struct KeyCheckTests {

    private let key = UUID()
    private let otherKey = UUID()
    private let moduleId = UUID()

    // MARK: - Which models are asked

    @Test("Проверяются модели, которые с этим ключом выбраны в модулях, каждая один раз")
    func modelsOfTheKeysUses() {
        let uses = [
            KeyCheck.Use(context: .errorFix, keyId: key, model: "gemini-3.8-flash"),
            KeyCheck.Use(context: .textPolish, keyId: key, model: "gemini-flash-lite-latest"),
            KeyCheck.Use(context: .customModule(moduleId), keyId: key, model: "gemini-3.8-flash"),
            KeyCheck.Use(context: .customModule(UUID()), keyId: otherKey, model: "gemini-2.5-flash-lite"),
        ]
        #expect(KeyCheck.models(for: key, provider: .gemini, uses: uses)
                == ["gemini-3.8-flash", "gemini-flash-lite-latest"])
    }

    @Test("Ключ без модулей проверяется моделью провайдера по умолчанию")
    func unusedKeyChecksDefault() {
        #expect(KeyCheck.models(for: key, provider: .anthropic, uses: []) == ["claude-haiku-5-5"])
        let foreign = [KeyCheck.Use(context: .errorFix, keyId: otherKey, model: "gpt-5")]
        #expect(KeyCheck.models(for: key, provider: .openai, uses: foreign) == ["gpt-6-luna"])
    }

    @Test("Распознавание OpenAI не проверяется чат-запросом: там своя транскрипционная модель")
    func openAIRecognitionSkipped() {
        let uses = [
            KeyCheck.Use(context: .voiceToText, keyId: key, model: "gpt-5"),
            KeyCheck.Use(context: .textPolish, keyId: key, model: "gpt-4o-mini"),
        ]
        #expect(KeyCheck.models(for: key, provider: .openai, uses: uses) == ["gpt-4o-mini"])
    }

    @Test("Распознавание Gemini проверяется: его модель и есть модель запроса")
    func geminiRecognitionChecked() {
        let uses = [KeyCheck.Use(context: .voiceToText, keyId: key, model: "gemini-3.8-flash")]
        #expect(KeyCheck.models(for: key, provider: .gemini, uses: uses) == ["gemini-3.8-flash"])
    }

    @Test("Пустое имя модели не уходит в запрос")
    func blankModelIgnored() {
        let uses = [KeyCheck.Use(context: .errorFix, keyId: key, model: "  ")]
        #expect(KeyCheck.models(for: key, provider: .gemini, uses: uses) == ["gemini-flash-latest"])
    }

    // MARK: - Verdict

    @Test("Все модели ответили — ключ «ок»")
    func allAnswered() {
        let verdict = KeyCheck.verdict([.init(model: "a", failure: nil), .init(model: "b", failure: nil)])
        #expect(verdict == KeyCheck.Verdict(state: .success, badModels: []))
    }

    @Test("Одна модель недоступна — «не та модель» и именно она в списке, даже если другая ответила")
    func oneBadModel() {
        let verdict = KeyCheck.verdict([.init(model: "a", failure: nil), .init(model: "b", failure: .badModel)])
        #expect(verdict == KeyCheck.Verdict(state: .failure(.badModel), badModels: ["b"]))
    }

    @Test("Отказ ключа или счёта важнее «не той модели»: иначе человек пойдёт менять модель")
    func keyLevelFailureWins() {
        let verdict = KeyCheck.verdict([.init(model: "a", failure: .badModel), .init(model: "b", failure: .rejected)])
        #expect(verdict == KeyCheck.Verdict(state: .failure(.rejected), badModels: []))
        let offline = KeyCheck.verdict([.init(model: "a", failure: .offline)])
        #expect(offline.state == .failure(.offline))
    }

    // MARK: - Where it is fixed

    @Test("Модули с недоступной моделью находятся по ключу и модели")
    func affectedModules() {
        let errorFix = KeyCheck.Use(context: .errorFix, keyId: key, model: "good")
        let custom = KeyCheck.Use(context: .customModule(moduleId), keyId: key, model: "bad")
        let foreign = KeyCheck.Use(context: .textPolish, keyId: otherKey, model: "bad")
        let affected = KeyCheck.affected(uses: [errorFix, custom, foreign], keyId: key,
                                         provider: .gemini, badModels: ["bad"])
        #expect(affected == [custom])
    }

    // MARK: - Reading the answer

    private func validateError(_ domain: String, _ code: Int, _ body: String = "") -> NSError {
        NSError(domain: domain, code: code, userInfo: [NSLocalizedDescriptionKey: body])
    }

    @Test("Код ответа проверки разбирается в причину")
    func statusCodes() {
        #expect(classifyKeyFailure(validateError("OpenAIValidate", 401)) == .rejected)
        // 403 is "no access", not "rejected": the key is known, it just can't use this model.
        #expect(classifyKeyFailure(validateError("GeminiValidate", 403)) == .noModelAccess)
        #expect(classifyKeyFailure(validateError("OpenAIValidate", 403)) == .noModelAccess)
        #expect(classifyKeyFailure(validateError("AnthropicValidate", 403)) == .noModelAccess)
        #expect(classifyKeyFailure(validateError("GeminiValidate", 404)) == .badModel)
        #expect(classifyKeyFailure(validateError("OpenAIValidate", 429)) == .quota)
        #expect(classifyKeyFailure(validateError("AnthropicValidate", 529)) == .provider)
    }

    @Test("Нет сети — «нет сети», а не отказ ключа")
    func offline() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        #expect(classifyKeyFailure(error) == .offline)
    }

    @Test("Денежный отказ Anthropic узнаётся по телу раньше кода")
    func anthropicMoney() {
        let body = #"{"type":"error","error":{"type":"invalid_request_error","message":"Your credit balance is too low to access the Anthropic API."}}"#
        #expect(classifyKeyFailure(validateError("AnthropicValidate", 400, body)) == .noCredit)
    }
}
