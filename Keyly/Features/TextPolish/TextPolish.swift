import Foundation

/// Where and with what to process text: provider, key and model as ONE value.
///
/// As three separate parameters they drifted out of sync: `TextPolisher` got the key and the
/// model but never the provider — and silently assumed it was always OpenAI. A user with a
/// Gemini key paid for that with processing failures and no explainable reason. Bundled
/// together, the three fields are read from the store in one go and can't diverge.
struct TextPolishTarget {
    let provider: APIProvider
    let apiKey: String
    let model: String

    /// No key — nothing to process with.
    var isUsable: Bool { !apiKey.isEmpty }
}

extension TextPolishTarget {
    /// Where VOICE text processing goes: provider, key and model — in ONE store read.
    ///
    /// One home for dictation and the voice try-out. While it lived inside `VoiceToTextManager`,
    /// the try-out had no way to process text "the way dictation does" without a second copy —
    /// and two copies of "which key, which model" drift apart on the first change.
    ///
    /// These used to be two methods (`postProcessKey` and `postProcessModel`), and the provider
    /// wasn't read at all: `TextPolisher` assumed post-processing was always OpenAI. With a Gemini
    /// key the user got a 401 and a "Couldn't polish" message without a reason. Post-processing
    /// goes to the PROCESSING key chosen on the voice screen (`.textPolish`) — by default "same as
    /// recognition", or its own key, which may be a provider that can't recognise speech (Claude).
    /// Regardless of who did the recognition: the local model also sends text to the cloud here.
    @MainActor
    static func forVoice() -> TextPolishTarget {
        let store = APIKeyStore.shared
        let selection = store.currentSelection(for: .textPolish)
        let entry = store.entry(for: selection)
        let provider = entry?.provider ?? selection.provider
        return TextPolishTarget(provider: provider,
                                apiKey: entry?.value ?? "",
                                model: voiceModel(provider: provider))
    }

    /// The transcript POST-PROCESSING model: the chat model from the picker. A transcription model
    /// must not get here — it doesn't accept a chat request, and post-processing silently failed
    /// with a "Processing failed" badge instead of paragraphs. The fallback model is taken from the
    /// CURRENT provider: substituting the OpenAI default for a Gemini key would just trade one
    /// failure for another.
    @MainActor
    private static func voiceModel(provider: APIProvider) -> String {
        let picked = APIKeyStore.shared.model(for: .textPolish)
        let resolved = TextPolishModel.resolve(picked: picked,
                                               transcriptionModelIDs: Set(TranscriptionModelCatalog.openAIIDs),
                                               fallback: provider.defaultModel)
        if resolved != picked {
            Log.warn(.voice, "VoiceToText: в пикере осталась транскрипционная модель «\(picked)» — обрабатываем текст запасной чат-моделью \(provider.title)")
        }
        return resolved
    }
}

/// The single point where a model processes text.
///
/// This used to be spread across three places with different trigger conditions:
/// `TranscriptionService` formatted only on the OpenAI branch, `VoiceToTextManager` kept its own
/// copy for the fallback path (and in one scenario both ran back to back — a double paid
/// request), and the local model and Gemini went through neither. Hence "text isn't split into
/// paragraphs" and "anglicisms aren't fixed": the setting was on, but the code path ignored it.
@MainActor
enum TextPolisher {

    static var level: TextPolishLevel {
        TextPolishLevel(rawValue: UserDefaults.standard.string(forKey: SettingsKeys.textPolishLevel) ?? "")
            ?? .default
    }

    /// Processes the text for DICTATION. On ANY error returns the original: losing the processing
    /// is better than losing the result — it represents seconds of the user's speech and money
    /// paid for transcription.
    ///
    /// A failure must not be silent — from outside it looks like "the setting doesn't work" — so
    /// every reason except an empty answer is announced (toast, badge as the fallback).
    /// `level` defaults to `nil` — read from settings. The parameter default can't be computed from
    /// `TextPolisher.level`: default values are evaluated outside actor isolation, while the
    /// setting lives on the main actor.
    static func apply(_ text: String, level explicitLevel: TextPolishLevel? = nil,
                      target: TextPolishTarget) async -> String {
        let result = await outcome(for: text, level: explicitLevel, target: target)
        switch result {
        case .needsKey: presentMissingKey(level: explicitLevel ?? Self.level)
        case .answered: await announce(BadgeText.polishAnswered)
        case .failed:   await announce(BadgeText.polishFailed)
        // An empty model answer was never announced: the original simply goes back.
        case .polished, .notRequested, .emptyAnswer: break
        }
        return result.text(original: text)
    }

    /// Processes the text and returns the OUTCOME, showing nothing. The voice try-out calls this
    /// directly: it shows the reason in its own result block, and a toast on top of that would
    /// say the same thing twice in two places.
    ///
    /// No key (local model without a key) → processing is impossible, the text stays as is.
    /// This must not be silent, so it's logged: from outside it looks like "the setting doesn't work".
    static func outcome(for text: String, level explicitLevel: TextPolishLevel? = nil,
                        target: TextPolishTarget) async -> TextPolishOutcome {
        let level = explicitLevel ?? Self.level
        guard let system = TextPolishPrompt.system(for: level) else { return .notRequested }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notRequested }
        guard target.isUsable else {
            Log.warn(.voice, "TextPolisher: уровень «\(level.rawValue)» требует ключа, его нет — текст без обработки")
            return .needsKey
        }
        do {
            // The provider DECIDES the route. Previously both level branches hit OpenAI no matter
            // whose key was selected — so a Gemini key was sent to api.openai.com and got a 401.
            // The user's text goes WRAPPED: the `user` role in chat/completions is both a command
            // channel and a data channel, so the boundary must be marked explicitly
            // (`PromptGuardrails`).
            let payload = PromptGuardrails.fenced(text)
            let result = try await LLMCompletion.complete(provider: target.provider,
                                                          systemPrompt: system, userText: payload,
                                                          model: target.model, apiKey: target.apiKey,
                                                          temperature: 0)
            // Strip the fences BEFORE judging: the model repeats them even though the prompt says
            // not to (seen in practice), and the guard would count them as added words.
            let clean = PromptGuardrails.unfenced(result)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // An empty model answer is a failure, not "the text turned out empty": keep the original.
            guard !clean.isEmpty else { return .emptyAnswer }

            // THE MODEL MAY HAVE ANSWERED INSTEAD OF EDITING (a recurring real-world problem).
            // The ban in the prompt relies on the model's obedience and can only be verified with
            // a real call; here we look at the RESULT and so catch a failure regardless. If it
            // failed, the user gets THEIR OWN text back — dictating a question must return the
            // question, not an answer to it.
            if let strictness = TextPolishGuard.strictness(for: level),
               case .rejected(let reason) = TextPolishGuard.judge(input: text, output: clean,
                                                                  strictness: strictness) {
                Log.warn(.voice, "TextPolisher: модель \(reason.explanation) вместо обработки — "
                               + "отдаём текст человека без изменений (уровень «\(level.rawValue)»)")
                return .answered
            }
            // Both prompts forbid a final period the person didn't say; gpt-6-luna adds one anyway
            // (10 of 16 real calls, 13.12.2026), and a period lands mid-sentence when the person
            // keeps typing after the dictation.
            return .polished(TrailingPeriod.matching(clean, input: text))
        } catch {
            Log.warn(.voice, "TextPolisher: обработка через \(target.provider.title) не удалась (\(LogSanitizer.sanitize(error.localizedDescription))) — текст без обработки")
            return .failed
        }
    }

    /// Who shows the badge. Set by the same layer as for the other services.
    @MainActor static weak var badgePresenter: BadgePresenting?
    /// "Needs an API key" with a way out: the shared toast whose click opens the PROCESSING key
    /// sheet on the voice screen. It used to be a "Tidy up: key needed" line with nowhere to go.
    @MainActor static weak var missingKeyPresenter: MissingKeyPresenting?
    /// Who shows the toast. A processing failure goes to a TOAST: the text is in place, raw, and
    /// the message must not sit as a badge over the line — that reads as failure of the whole
    /// dictation, even though the dictated text was inserted.
    @MainActor static weak var errorToastPresenter: VoiceErrorToastPresenting?

    /// The feature is named by the level the person picked ("Tidy up", "Tidy up and rewrite").
    private static func presentMissingKey(level: TextPolishLevel) {
        missingKeyPresenter?.presentMissingKey(for: .textPolish, feature: "polish.\(level.rawValue)".loc)
    }

    /// A processing failure WITHOUT a message silently loses the setting: the user picked
    /// "Tidy up", got raw text and concluded the switch does nothing. That's exactly what
    /// happened in practice (offline + "Tidy up"): "saw no difference at all".
    ///
    /// The ORIGINAL text is returned — losing the dictation because polishing failed would be
    /// worse than silence. The badge only explains why it's raw.
    private static func announce(_ badge: @autoclosure @escaping () -> BadgeMessage) async {
        await MainActor.run {
            // A toast if there's someone to show it: it has room for the reason and sits under the
            // menu bar icon, not over the text. The badge is the fallback.
            if let toast = errorToastPresenter {
                toast.showVoiceErrorToast(message: badge().text)
            } else {
                badgePresenter?.showBadge(badge())
            }
        }
    }
}
