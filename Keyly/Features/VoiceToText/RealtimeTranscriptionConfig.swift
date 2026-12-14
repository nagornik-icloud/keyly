import Foundation

/// The `audio.input.transcription` block of the realtime `session.update`. Pure, so a test can pin
/// what actually goes to the server — the client itself needs a live WebSocket.
enum RealtimeTranscriptionConfig {

    /// `delay: "xhigh"` — the server buffer before it sends us a chunk.
    ///
    /// The `prompt` field goes only to a model that accepts it (`TranscriptionPrompt.acceptsPrompt`).
    /// `gpt-realtime-whisper` rejects it: the server answers session.update with "The 'prompt'
    /// parameter is not supported for this model", the stream dies before the first word, and
    /// dictation silently falls back to the file path — to the user it looks like "live recognition
    /// doesn't work". Checked on the live API: with the field — the error, without
    /// it — 34 delta events for one phrase.
    ///
    /// What protects this path from "answering the speech" is structural, not the prompt:
    /// `turn_detection: NSNull()` in the session and the item role filter in `isHumanSpeech`.
    ///
    /// `language` — `nil` for "Auto (ru + en)": the field is left out and the server detects the
    /// language itself. It used to send "ru" for "Auto". Checked on the live API: without
    /// the field an English and a Russian phrase both came back right, with deltas while speaking.
    ///
    /// `delay` is accepted only by the streaming model; `gpt-4o-*-transcribe` and `whisper-1` answer
    /// session.update with "The 'delay' parameter is not supported for this model" (same probe) —
    /// they never get here (`RecognitionModelPlan.streamingOpenAI`).
    static func transcription(model: String, language: String?) -> [String: Any] {
        var block: [String: Any] = [
            "model": model,
            "delay": "xhigh"
        ]
        if let language { block["language"] = language }
        if TranscriptionPrompt.acceptsPrompt(model) {
            block["prompt"] = TranscriptionPrompt.text(forModel: model, language: language)
        }
        return block
    }
}
