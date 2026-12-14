import Foundation

struct TranscriptionModel: Hashable {
    let id: String
    let displayName: String
}

enum TranscriptionModelCatalog {
    /// One model. gpt-4o-mini-transcribe, gpt-4o-transcribe and whisper-1 shut down on 26.02.2027
    /// (https://developers.openai.com/api/docs/deprecations); gpt-transcribe is OpenAI's recommended
    /// file model. Checked with real requests on 13.12.2026: same endpoint, same speed (~1.3 s for a
    /// 5 s phrase), it takes `language` (a bad code → 400) and `prompt`, and with the verbatim
    /// instruction it writes down a spoken question instead of answering it. A saved choice of an
    /// old model reads as this one (`selectedOpenAI`, `RecognitionModelPlan`).
    static let openAI: [TranscriptionModel] = [
        TranscriptionModel(id: "gpt-transcribe", displayName: "gpt-transcribe")
    ]

    static var openAIIDs: [String] { openAI.map(\.id) }

    /// The RECOGNITION model the product picks by itself.
    ///
    /// There is no point letting the user choose: only one is reasonable here, and a choice of three
    /// caused exactly the bug that made transcript post-processing silently fail — the selected
    /// transcription model ended up in a chat request, which doesn't accept it.
    static let openAIDefaultID = "gpt-transcribe"

    /// The recognition model selected by the user. A value outside the catalog (coming from old
    /// settings where the key was shared with the processing model) is replaced with the default:
    /// a chat model must not be sent for recognition.
    @MainActor
    static var selectedOpenAI: String {
        let stored = UserDefaults.standard.string(forKey: SettingsKeys.voiceTranscriptionModel) ?? ""
        return openAIIDs.contains(stored) ? stored : openAIDefault
    }

    /// What the picker offers in this method and which model really recognises
    /// (`RecognitionModelPlan`). In "Type while speaking" that is the streaming model, whatever
    /// file model is stored.
    @MainActor
    static func plan(for mode: VoiceRecognitionMode) -> RecognitionModelPlan.Plan {
        RecognitionModelPlan.plan(for: mode,
                                  stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceTranscriptionModel),
                                  fileModels: openAIIDs)
    }

    static var openAIDefault: String { openAI[0].id }

    static func openAIModel(id: String) -> TranscriptionModel? {
        openAI.first { $0.id == id }
    }
}
