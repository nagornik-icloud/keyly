import Foundation

/// Where a key may stand and which key voice processing actually uses.
///
/// Pure decisions, apart from the store: `APIKeyStore` reads and writes `UserDefaults` on the main
/// actor and can't be linked into the test package. Every rule that changes where the user's text
/// or audio goes lives here and is covered by `APIKeySelectionRulesTests`.
enum APIKeySelectionRules {

    /// Sentinel for "no key selected". BYOK only: there is no shared built-in key; until the user
    /// adds their own, AI modules show "no key".
    static let noKeyId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    static func emptySelection() -> APIKeySelection {
        APIKeySelection(provider: .openai, keyId: noKeyId, model: APIProvider.openai.defaultModel)
    }

    // MARK: - Recognition barrier

    /// The ONE barrier for "a key that can't recognise speech never reaches recognition".
    ///
    /// Without it a Claude key in the voice selection would look like "a key is there" to seven
    /// places (refusal before recording, "cloud while the model is missing", Overview, the header
    /// pill, the try-out, the recognition blocks) — and the recording would be lost only after
    /// the user had spoken. Here such a selection simply reads as "no key".
    static func recognitionSelection(_ stored: APIKeySelection) -> APIKeySelection {
        stored.provider.canTranscribe ? stored : emptySelection()
    }

    // MARK: - Processing key

    struct PolishResolution: Equatable {
        /// The key and model processing really uses.
        let selection: APIKeySelection
        /// "Same as recognition" — the key follows the recognition key.
        let inheritsKey: Bool
    }

    /// Which key and model voice processing uses.
    ///
    /// - nothing stored → the recognition key AND the recognition selection's model: exactly what
    ///   everyone had before processing got its own choice, with nothing written;
    /// - "same as recognition" with its own model → the recognition key, processing's model — but
    ///   only while the recognition key is of the provider that model was picked for (a `gpt-*`
    ///   name sent to Gemini is a guaranteed failure);
    /// - its own key → that key; if the key was deleted, back to "same as recognition", so text
    ///   never goes to a key that no longer exists.
    static func polishSelection(stored: TextPolishSelection?,
                                recognition: APIKeySelection,
                                isLive: (APIKeySelection) -> Bool) -> PolishResolution {
        if let stored, !stored.inheritsKey {
            let own = APIKeySelection(provider: stored.provider, keyId: stored.keyId, model: stored.model)
            if isLive(own) { return PolishResolution(selection: own, inheritsKey: false) }
            return PolishResolution(selection: recognition, inheritsKey: true)
        }
        var selection = recognition
        if let stored, stored.provider == recognition.provider,
           let model = stored.model, !model.isEmpty {
            selection.model = model
        }
        return PolishResolution(selection: selection, inheritsKey: true)
    }

    /// What a model change while "same as recognition" stores: the key keeps following
    /// recognition, only the model becomes processing's own. Switching the model must not silently
    /// pin the key — after that, changing the recognition key would stop affecting processing.
    static func polishSelectionAfterModelChange(stored: TextPolishSelection?,
                                                recognitionProvider: APIProvider,
                                                model: String) -> TextPolishSelection {
        if var own = stored, !own.inheritsKey {
            own.model = model
            return own
        }
        return .inherited(model: model, pickedFor: recognitionProvider)
    }

    // MARK: - New key

    enum NewKeyTarget: Hashable {
        case errorFix
        case recognition
        /// Processing gets the key as ITS OWN choice.
        case polish
    }

    /// Where a just-added key goes by itself.
    ///
    /// - typos and recognition take it only if they have no key (BYOK: work right after adding,
    ///   without an extra "choose a key" step), recognition — only from a provider that can
    ///   recognise speech;
    /// - processing takes it as its own choice when it would otherwise stay without a key (the
    ///   first and only key is Claude: recognition can't take it, "same as recognition" would
    ///   inherit nothing, and "Tidy up" would ask for a key the user has just added), or when the
    ///   key was added from the processing picker — that is what the user asked for there.
    static func targetsForNewKey(provider: APIProvider,
                                 errorFixHasKey: Bool,
                                 recognitionHasKey: Bool,
                                 polishHasOwnKey: Bool,
                                 addedForPolish: Bool) -> Set<NewKeyTarget> {
        var out = Set<NewKeyTarget>()
        if !errorFixHasKey { out.insert(.errorFix) }
        let recognitionTakes = !recognitionHasKey && provider.canTranscribe
        if recognitionTakes { out.insert(.recognition) }
        let polishHasKeyAfter = polishHasOwnKey || recognitionHasKey || recognitionTakes
        if addedForPolish || !polishHasKeyAfter { out.insert(.polish) }
        return out
    }

    // MARK: - Deleting a key

    enum PolishAfterDelete: Equatable {
        /// Processing does not use this key as its own choice.
        case unaffected
        /// Processing falls back to the recognition key — text starts going to another key.
        case movesToRecognition(keyId: UUID)
        /// Processing is left with no key at all.
        case losesKey
    }

    /// What happens to processing when a key is deleted — so the confirmation can SAY where the
    /// text will go instead of silently rerouting it.
    static func polishAfterDeleting(keyId: UUID,
                                    stored: TextPolishSelection?,
                                    recognitionKeyId: UUID) -> PolishAfterDelete {
        guard let stored, !stored.inheritsKey, stored.keyId == keyId else { return .unaffected }
        if recognitionKeyId != noKeyId, recognitionKeyId != keyId {
            return .movesToRecognition(keyId: recognitionKeyId)
        }
        return .losesKey
    }

    // MARK: - "Active" label

    /// "Active" = the key stands everywhere ITS PROVIDER can work. A Claude key can't recognise
    /// speech, so for it "everywhere" is typos + voice processing; requiring recognition would mean
    /// the label never lights up.
    static func isActiveEverywhere(keyId: UUID, provider: APIProvider,
                                   errorFixKeyId: UUID, recognitionKeyId: UUID,
                                   polishKeyId: UUID) -> Bool {
        guard errorFixKeyId == keyId, polishKeyId == keyId else { return false }
        return provider.canTranscribe ? recognitionKeyId == keyId : true
    }
}
