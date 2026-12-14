import Foundation

/// The "Voice" screen's mode × row table: which key row is live, which is dimmed and why, what the
/// recognition key menu offers, and when the local model strip shows under the method cards.
///
/// A PURE type (catalog keys only, the screen localizes them): the screen in three steps rests
/// on this table, and a table is checked by tests, not by eye mode by mode.
enum VoiceScreenRules {

    /// A key row: live, or dimmed with the catalog key of its reason (dimmed, never hidden).
    enum Row: Equatable {
        case live
        case dimmed(reasonKey: String)
    }

    /// Recognition key and model. In "Local model" speech never goes out on a key — not even while
    /// the model is missing (local was chosen, so it stays local).
    static func recognitionRow(mode: VoiceRecognitionMode) -> Row {
        mode == .onDevice ? .dimmed(reasonKey: "voice.recognitionKey.notNeeded") : .live
    }

    /// Providers the recognition key menu offers. Claude never: it can't recognise speech. "Type while
    /// speaking" streams through OpenAI only — a Gemini key picked there would only switch the method
    /// away by itself.
    static func recognitionProviders(mode: VoiceRecognitionMode) -> [APIProvider] {
        mode == .cloudLive ? [.openai] : APIProvider.transcribing
    }

    /// Whether processing offers "Same as recognition". In "Local model" it would point at a row
    /// dimmed as "not needed": the field shows the key itself instead.
    static func processingOffersInherit(mode: VoiceRecognitionMode) -> Bool {
        mode != .onDevice
    }

    /// Processing key and model. Dimmed on "As spoken" — but only once a key is there: without one
    /// this row is the only place to add the key that unlocks "Tidy up", and the levels' reason points
    /// to it ("picked in the Processing key and model block").
    static func processingRow(level: TextPolishLevel, hasProcessingKey: Bool) -> Row {
        !level.requiresLLM && hasProcessingKey ? .dimmed(reasonKey: "voice.model.needsPolish") : .live
    }

    /// Whether the local model strip shows under the method cards. Always for "Local model". For a
    /// cloud method only while there is something to manage there: a running download (it must stay
    /// stoppable) or the files on disk (size, Finder, delete). A cloud pick doesn't need the model,
    /// so "not downloaded" and a failed download say nothing under it.
    static func showsModelStrip(mode: VoiceRecognitionMode, state: LocalModelState, filesOnDisk: Bool) -> Bool {
        if mode == .onDevice { return true }
        switch state {
        case .downloading, .ready: return true
        case .notLoaded:           return filesOnDisk
        case .failed:              return false
        }
    }
}
