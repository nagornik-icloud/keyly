import Foundation

/// Transcribes an audio file, automatically cycling through keys and providers.
@MainActor
final class TranscriptionService {
    weak var errorToastPresenter: VoiceErrorToastPresenting?

    func transcribe(url: URL) async throws -> String {
        let store = APIKeyStore.shared
        let primarySelection = store.currentSelection(for: .voiceToText)
        let primaryProvider = primarySelection.provider
        // A provider that can't recognise speech never gets here (the store's recognition barrier
        // turns its selection into "no key"); checked again BEFORE the retry loop so such a key
        // could never produce "retrying with the same key / another key" toasts and pauses.
        guard primaryProvider.canTranscribe else {
            throw NSError(domain: "VoiceToText", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "voice.err.cannotTranscribe".loc(primaryProvider.title)])
        }
        // Other providers that could recognise — named in the log only, never switched to.
        let otherProviders = APIProvider.transcribing.filter { $0 != primaryProvider }

        let allPrimaryKeys = store.availableKeys(for: primaryProvider)
        var orderedPrimaryKeys: [APIKeyEntry] = []
        if let selected = store.entry(for: primarySelection) {
            orderedPrimaryKeys.append(selected)
            orderedPrimaryKeys += allPrimaryKeys.filter { $0.id != selected.id }
        } else {
            orderedPrimaryKeys = allPrimaryKeys
        }
        let otherKeys = otherProviders.flatMap { store.availableKeys(for: $0) }

        var lastError: Error? = nil

        // Selected key up to 2 attempts, the others once. What failed decides what's next:
        // a bad request stops (every key would fail the same way, no point sending the
        // audio around), a refused key moves on, network/server trouble repeats.
        keys: for (keyIndex, entry) in orderedPrimaryKeys.enumerated() {
            let maxAttempts = keyIndex == 0 ? 2 : 1
            for attempt in 1...maxAttempts {
                if lastError != nil {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    let message = attempt == 2 ? "voice.retry.sameKey" : "voice.retry.otherKey"
                    errorToastPresenter?.showVoiceInfoToast(message: message.loc(primaryProvider.title), kind: .progress)
                }
                do {
                    return try await callTranscription(entry: entry, provider: primaryProvider,
                                                       model: primarySelection.model, url: url)
                } catch {
                    // A cancelled transcription must not go on to try other keys.
                    if Task.isCancelled || error is CancellationError { throw error }
                    lastError = error
                    errorToastPresenter?.showVoiceErrorToast(
                        message: Self.userMessage(for: error, provider: primaryProvider))
                    switch TranscriptionFailure.classify(error) {
                    case .badRequest: break keys
                    case .keySpecific: continue keys
                    case .transient: continue
                    }
                }
            }
        }

        // There is no switching to ANOTHER provider here anymore.
        //
        // The keys screen promises the user literally: "The key is stored on this computer and
        // goes only to the SELECTED provider". The code broke that promise: when all OpenAI keys
        // failed, the recording silently went to Gemini (and vice versa) — the user's audio went to
        // someone they didn't choose, and they learned about it from a toast after it was sent.
        // Same class as never silently replacing the selected mode with another one — only the
        // stakes are higher here, because the DATA route changes.
        //
        // Cycling through keys WITHIN the selected provider stays: the route doesn't change there.
        if !otherKeys.isEmpty {
            let names = otherProviders.map(\.title).joined(separator: ", ")
            Log.info(.voice, "TranscriptionService: ключи \(primaryProvider.title) исчерпаны; ключи \(names) есть, но автоматически на них не переходим — провайдера выбирает человек")
        }

        throw lastError ?? NSError(domain: "VoiceToText", code: -1,
                                   userInfo: [NSLocalizedDescriptionKey: "voice.err.allKeysFailed".loc])
    }

    // MARK: - API dispatch

    private func callTranscription(entry: APIKeyEntry, provider: APIProvider,
                                   model: String?, url: URL) async throws -> String {
        try provider.ensureKeyBelongs(entry.value)
        let audioData = try Data(contentsOf: url)
        // The dictation language reaches the file path too: it used to be read only by the live
        // stream, and "English" changed nothing here. `nil` — "Auto", the model detects it.
        let language = await MainActor.run { VoiceLanguage.stored.apiCode }
        switch provider {
        case .openai:
            // The model comes from the Voice screen picker; the key's model is for text processing.
            let t = await MainActor.run { TranscriptionModelCatalog.selectedOpenAI }
            // Text post-processing is NOT done here: it is shared by all recognition paths and
            // lives in `TextPolisher`. Formatting used to exist only in this branch — both Gemini
            // and the local model returned raw text, and the setting looked broken.
            return try await OpenAIClient.transcribe(audioData: audioData, model: t,
                                                     prompt: TranscriptionPrompt.text(forModel: t, language: language),
                                                     language: language,
                                                     apiKey: entry.value,
                                                     filename: url.lastPathComponent)
        case .gemini:
            // Through `RetiredModels` like every other read of a saved model: a Gemini model shut
            // down after it was picked would fail every dictation.
            let m = RetiredModels.usable(model ?? entry.model ?? provider.defaultModel, provider: provider)
            // Gemini has no language parameter: the language goes in the prompt's biasing.
            return try await GeminiClient.transcribe(audioData: audioData, model: m,
                                                     prompt: TranscriptionPrompt.text(forModel: m, language: language),
                                                     apiKey: entry.value)
        case .anthropic:
            // Unreachable: `transcribe` refuses such a provider before the loop. The switch must
            // still name it — and must not send audio anywhere.
            throw NSError(domain: "VoiceToText", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "voice.err.cannotTranscribe".loc(provider.title)])
        }
    }

    // MARK: - Human-readable errors

    /// What a failed recognition means for the person — ONE reading (`TranscriptionFailureReason`)
    /// for the dictation toasts, the live fallback and the try-out on the voice screen. The try-out
    /// used to swallow the error and say "Nothing was heard — check the microphone" for a dead key,
    /// no network or an empty balance.
    static func userMessage(for error: Error, provider: APIProvider) -> String {
        switch TranscriptionFailureReason.of(error) {
        case .otherProvider(let name): return "keys.format.otherProvider".loc(name)
        case .ownMessage(let text):    return text
        case .quota:       return "voice.err.quota".loc(provider.title)
        case .offline:     return "voice.err.offline".loc
        case .timeout:     return "voice.err.timeout".loc
        case .network:     return "voice.err.network".loc
        case .badRequest:  return "voice.err.badRequest".loc
        case .key:         return "voice.err.key".loc
        case .model:       return "voice.err.model".loc
        case .tooLarge:    return "voice.err.tooLarge".loc
        case .rateLimit:   return "voice.err.rateLimit".loc
        case .server:      return "voice.err.server".loc
        case .badResponse: return "voice.err.badResponse".loc
        case .noText:      return "voice.err.noText".loc
        case .generic:     return "voice.err.generic".loc
        }
    }
}
