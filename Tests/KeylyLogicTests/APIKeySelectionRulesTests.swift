import Foundation
import Testing
@testable import KeylyLogic

/// Where a key may stand and which key voice processing uses. Every rule here decides where the
/// user's audio or text goes, so each branch is pinned.
struct APIKeySelectionRulesTests {

    private let openAIKey = UUID()
    private let geminiKey = UUID()
    private let claudeKey = UUID()
    private let noKey = APIKeySelectionRules.noKeyId

    private func sel(_ provider: APIProvider, _ id: UUID, _ model: String? = nil) -> APIKeySelection {
        APIKeySelection(provider: provider, keyId: id, model: model)
    }

    /// Keys that exist in these tests.
    private func live(_ ids: UUID...) -> (APIKeySelection) -> Bool {
        { ids.contains($0.keyId) }
    }

    // MARK: - Recognition barrier

    @Test("Сохранённый ключ Anthropic в распознавании читается как «ключа нет»")
    func storedAnthropicRecognitionReadsEmpty() {
        let result = APIKeySelectionRules.recognitionSelection(sel(.anthropic, claudeKey, "claude-haiku-5-5"))
        #expect(result == APIKeySelectionRules.emptySelection())
        #expect(result.keyId == noKey)
    }

    @Test("Ключи OpenAI и Gemini проходят в распознавание как есть")
    func transcribingProvidersPass() {
        let openai = sel(.openai, openAIKey, "gpt-4.1-mini")
        let gemini = sel(.gemini, geminiKey, "gemini-flash-latest")
        #expect(APIKeySelectionRules.recognitionSelection(openai) == openai)
        #expect(APIKeySelectionRules.recognitionSelection(gemini) == gemini)
    }

    @Test("Новый ключ Anthropic не уходит в распознавание автоматически")
    func newAnthropicKeyNeverAutoRecognises() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .anthropic, errorFixHasKey: false, recognitionHasKey: false,
            polishHasOwnKey: false, addedForPolish: false)
        #expect(!targets.contains(.recognition))
        // …even when added from the processing picker.
        let fromPolish = APIKeySelectionRules.targetsForNewKey(
            provider: .anthropic, errorFixHasKey: true, recognitionHasKey: false,
            polishHasOwnKey: false, addedForPolish: true)
        #expect(!fromPolish.contains(.recognition))
    }

    // MARK: - Processing selection

    @Test("Нет своей выборки — обработка наследует ключ И модель распознавания (поведение прежнее)")
    func noOwnSelectionInheritsKeyAndModel() {
        let recognition = sel(.openai, openAIKey, "gpt-4.1-mini")
        let r = APIKeySelectionRules.polishSelection(stored: nil, recognition: recognition, isLive: live(openAIKey))
        #expect(r.selection == recognition)
        #expect(r.inheritsKey)
    }

    @Test("Своя выборка — свой ключ и своя модель, в том числе Anthropic")
    func ownSelectionWins() {
        let recognition = sel(.openai, openAIKey, "gpt-4.1-mini")
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey, "claude-sonnet-5-5"))
        let r = APIKeySelectionRules.polishSelection(stored: own, recognition: recognition,
                                                     isLive: live(openAIKey, claudeKey))
        #expect(r.selection == sel(.anthropic, claudeKey, "claude-sonnet-5-5"))
        #expect(!r.inheritsKey)
    }

    @Test("Своя выборка с удалённым ключом — обработка наследует распознавание")
    func ownSelectionWithDeletedKeyFallsBack() {
        let recognition = sel(.openai, openAIKey, "gpt-4.1-mini")
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey, "claude-sonnet-5-5"))
        let r = APIKeySelectionRules.polishSelection(stored: own, recognition: recognition, isLive: live(openAIKey))
        #expect(r.selection == recognition)
        #expect(r.inheritsKey)
    }

    @Test("«Как у распознавания» со своей моделью — ключ распознавания, модель обработки")
    func inheritedKeyOwnModel() {
        let recognition = sel(.openai, openAIKey, "gpt-4.1-mini")
        let stored = TextPolishSelection.inherited(model: "gpt-4o", pickedFor: .openai)
        let r = APIKeySelectionRules.polishSelection(stored: stored, recognition: recognition, isLive: live(openAIKey))
        #expect(r.selection == sel(.openai, openAIKey, "gpt-4o"))
        #expect(r.inheritsKey)
    }

    /// A `gpt-*` model name sent with a Gemini key is a guaranteed failure.
    @Test("Распознавание сменило провайдера — модель обработки, выбранная для старого, не тянется")
    func inheritedModelOfAnotherProviderIsDropped() {
        let recognition = sel(.gemini, geminiKey, "gemini-flash-latest")
        let stored = TextPolishSelection.inherited(model: "gpt-4o", pickedFor: .openai)
        let r = APIKeySelectionRules.polishSelection(stored: stored, recognition: recognition, isLive: live(geminiKey))
        #expect(r.selection == recognition)
    }

    @Test("Смена модели при «Как у распознавания» не отвязывает ключ")
    func modelChangeKeepsInheritance() {
        let after = APIKeySelectionRules.polishSelectionAfterModelChange(
            stored: nil, recognitionProvider: .openai, model: "gpt-4o")
        #expect(after.inheritsKey)
        #expect(after.model == "gpt-4o")
        #expect(after.provider == .openai)
        // The resolved selection still follows the recognition key.
        let r = APIKeySelectionRules.polishSelection(stored: after, recognition: sel(.openai, openAIKey, "gpt-4.1-mini"),
                                                     isLive: live(openAIKey))
        #expect(r.selection.keyId == openAIKey)
        #expect(r.selection.model == "gpt-4o")
    }

    @Test("Смена модели при своём ключе меняет только модель")
    func modelChangeOnOwnKey() {
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey, "claude-haiku-5-5"))
        let after = APIKeySelectionRules.polishSelectionAfterModelChange(
            stored: own, recognitionProvider: .openai, model: "claude-opus-5-5")
        #expect(!after.inheritsKey)
        #expect(after.keyId == claudeKey)
        #expect(after.model == "claude-opus-5-5")
    }

    // MARK: - New key

    @Test("Пустое хранилище + ключ Anthropic → опечатки и обработка, распознавание пусто")
    func firstKeyAnthropic() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .anthropic, errorFixHasKey: false, recognitionHasKey: false,
            polishHasOwnKey: false, addedForPolish: false)
        #expect(targets == [.errorFix, .polish])
    }

    @Test("Пустое хранилище + ключ OpenAI → опечатки и распознавание, обработка наследует")
    func firstKeyOpenAI() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .openai, errorFixHasKey: false, recognitionHasKey: false,
            polishHasOwnKey: false, addedForPolish: false)
        #expect(targets == [.errorFix, .recognition])
    }

    @Test("Голос уже на OpenAI + добавлен Anthropic → обработка по-прежнему «как у распознавания»")
    func anthropicAfterOpenAILeavesPolishInherited() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .anthropic, errorFixHasKey: true, recognitionHasKey: true,
            polishHasOwnKey: false, addedForPolish: false)
        #expect(targets.isEmpty)
    }

    @Test("Ключ, добавленный из пикера обработки, становится ключом обработки")
    func addedFromPolishPicker() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .anthropic, errorFixHasKey: true, recognitionHasKey: true,
            polishHasOwnKey: false, addedForPolish: true)
        #expect(targets == [.polish])
    }

    @Test("Обработка на своём ключе Claude + добавлен OpenAI → распознавание берёт OpenAI, обработка остаётся")
    func ownPolishSurvivesNewRecognitionKey() {
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: .openai, errorFixHasKey: true, recognitionHasKey: false,
            polishHasOwnKey: true, addedForPolish: false)
        #expect(targets == [.recognition])
    }

    // MARK: - Deleting a key

    @Test("Удаление своего ключа обработки — обработка переходит на ключ распознавания")
    func deletingOwnPolishKeyMovesToRecognition() {
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey))
        #expect(APIKeySelectionRules.polishAfterDeleting(keyId: claudeKey, stored: own, recognitionKeyId: openAIKey)
                == .movesToRecognition(keyId: openAIKey))
    }

    @Test("Удаление своего ключа обработки без ключа распознавания — обработка остаётся без ключа")
    func deletingOwnPolishKeyWithoutRecognition() {
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey))
        #expect(APIKeySelectionRules.polishAfterDeleting(keyId: claudeKey, stored: own, recognitionKeyId: noKey)
                == .losesKey)
        // The same key in both places: after deletion there is nothing to fall back to.
        let ownOpenAI = TextPolishSelection.own(sel(.openai, openAIKey))
        #expect(APIKeySelectionRules.polishAfterDeleting(keyId: openAIKey, stored: ownOpenAI, recognitionKeyId: openAIKey)
                == .losesKey)
    }

    @Test("Удаление ключа, которым обработка не пользуется своим выбором, её не задевает")
    func deletingOtherKeyIsUnaffected() {
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey))
        #expect(APIKeySelectionRules.polishAfterDeleting(keyId: geminiKey, stored: own, recognitionKeyId: openAIKey)
                == .unaffected)
        #expect(APIKeySelectionRules.polishAfterDeleting(keyId: openAIKey, stored: nil, recognitionKeyId: openAIKey)
                == .unaffected)
    }

    // MARK: - "Active"

    @Test("«Активен» у ключа Anthropic — опечатки и обработка, без распознавания")
    func activeAnthropic() {
        #expect(APIKeySelectionRules.isActiveEverywhere(keyId: claudeKey, provider: .anthropic,
                                                        errorFixKeyId: claudeKey, recognitionKeyId: openAIKey,
                                                        polishKeyId: claudeKey))
        #expect(!APIKeySelectionRules.isActiveEverywhere(keyId: claudeKey, provider: .anthropic,
                                                         errorFixKeyId: claudeKey, recognitionKeyId: noKey,
                                                         polishKeyId: openAIKey))
    }

    @Test("«Активен» у ключа OpenAI — опечатки, распознавание и обработка")
    func activeOpenAI() {
        #expect(APIKeySelectionRules.isActiveEverywhere(keyId: openAIKey, provider: .openai,
                                                        errorFixKeyId: openAIKey, recognitionKeyId: openAIKey,
                                                        polishKeyId: openAIKey))
        // Processing on Claude: the OpenAI key is NOT used everywhere it could be.
        #expect(!APIKeySelectionRules.isActiveEverywhere(keyId: openAIKey, provider: .openai,
                                                         errorFixKeyId: openAIKey, recognitionKeyId: openAIKey,
                                                         polishKeyId: claudeKey))
    }

    // MARK: - Storage format

    @Test("Выборка обработки и контекст textPolish переживают сохранение")
    func codableRoundTrip() throws {
        let own = TextPolishSelection.own(sel(.anthropic, claudeKey, "claude-haiku-5-5"))
        let data = try JSONEncoder().encode(own)
        #expect(try JSONDecoder().decode(TextPolishSelection.self, from: data) == own)

        let context = try JSONEncoder().encode(APIKeyContext.textPolish)
        #expect(String(decoding: context, as: UTF8.self).contains("textPolish"))
        #expect(try JSONDecoder().decode(APIKeyContext.self, from: context) == .textPolish)
    }
}
