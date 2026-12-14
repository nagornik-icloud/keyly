import Foundation

/// Which OpenAI recognition models a method offers on screen and which one REALLY recognises.
/// Pure, so the screen, the dictation path and a test read one rule.
///
/// It used to be two unrelated facts: the picker offered the file models (with their prices) in
/// every method, while the live stream always went with a model hardcoded in the client. In "Type
/// while speaking" the choice was a phantom, the price on screen was another model's, and a stored
/// `whisper-1` — which never reached the stream — even switched the method off.
enum RecognitionModelPlan {

    /// Models that type WHILE the person speaks: the realtime session accepts them AND sends
    /// transcript deltas before the speech ends. Live probe — the app's own session
    /// (`RealtimeTranscriptionClient` + `RealtimeTranscriptionConfig`), a 5-second phrase streamed
    /// in real time, `turn_detection: null`, commit at the end:
    ///
    /// | model                  | accepted                      | deltas while speaking / total |
    /// |------------------------|-------------------------------|-------------------------------|
    /// | gpt-realtime-whisper   | yes                           | 17 / 22                       |
    /// | gpt-4o-transcribe      | only without `delay`          | 0 / 22 — all after the commit |
    /// | gpt-4o-mini-transcribe | only without `delay`          | 0 / 21 — all after the commit |
    /// | whisper-1              | only without `delay`          | 0 / 1 — the whole text at once|
    ///
    /// With `turn_detection: null` the commit is the stop press, and the stop path keeps only what
    /// was already typed — so the other three would type nothing at all.
    static let streamingOpenAI = ["gpt-realtime-whisper"]

    struct Plan: Equatable {
        /// What the model picker offers in this method.
        let offered: [String]
        /// The model that will recognise.
        let inUse: String
        /// A choice exists only with more than one model; otherwise the picker is dimmed and names
        /// the one that works.
        var isChoosable: Bool { offered.count > 1 }
    }

    /// - Parameters:
    ///   - stored: the picker's saved value (one setting for the file path).
    ///   - fileModels: the file-path catalog (`TranscriptionModelCatalog.openAIIDs`), default first.
    static func plan(for mode: VoiceRecognitionMode, stored: String?,
                     fileModels: [String]) -> Plan {
        let offered = mode.isLive ? streamingOpenAI : fileModels
        let inUse = stored.flatMap { offered.contains($0) ? $0 : nil } ?? offered[0]
        return Plan(offered: offered, inUse: inUse)
    }
}
