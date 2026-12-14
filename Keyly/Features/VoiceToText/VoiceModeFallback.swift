import Foundation

/// What each recognition method can rely on right now. Plain values — the observer reads the
/// store, the model state and the settings; the decision itself never touches them.
struct VoiceModeAvailability: Equatable {

    /// The local model's state, in the terms the decision needs.
    enum LocalModel: Equatable {
        /// Files on disk or loaded: dictation on this Mac works.
        case usable
        /// Not downloaded and nothing in flight.
        case missing
        /// Downloading, or a download/load failed. NOT "missing": it is being fixed or will be
        /// retried — leaving it would be a reaction to a passing state. Not a target either:
        /// dictation would refuse ("downloading N %" / "model failed").
        case unsettled
    }

    /// The key list is REAL. `false` in demo and QA runs and when the Keychain refused: the list
    /// is then "unknown", not "empty", and nothing may be switched because of it.
    var keysKnown: Bool
    /// A key that can recognise speech (OpenAI or Gemini) is selected for recognition.
    var hasRecognitionKey: Bool
    /// That key is OpenAI — the only provider that types while speaking.
    var recognitionKeyIsOpenAI: Bool
    // No recognition model here: live typing streams with its own model whatever file model is
    // stored (`RecognitionModelPlan`), so the stored one can't make it unavailable.
    var localModel: LocalModel
}

/// Why the method was switched. Stored with the switch, so the reason survives a restart.
enum VoiceModeSwitchReason: String, Codable, Equatable {
    /// Cloud method without a recognition key.
    case noRecognitionKey
    /// "Type while speaking" with a key that isn't OpenAI.
    case liveNeedsOpenAI
    /// No longer produced: the stored recognition model (`whisper-1`) was blamed for live typing,
    /// although the stream never used it. Kept only so a note saved by an older version still
    /// decodes — then the observer sees "live typing works" and returns the person to it.
    case liveModelCantStream
    // There is deliberately no "local model missing" reason: "On this Mac" is never left for the
    // cloud — without the model the press downloads it instead.
}

/// The record of an automatic change. Kept until the person picks a method by hand: someone
/// who restarts the app tomorrow must still be told why the method is not the one they set.
struct VoiceModeSwitchNote: Codable, Equatable {
    enum Kind: String, Codable, Equatable {
        /// Moved away from a method that stopped working.
        case switched
        /// Returned to the person's own choice once it worked again.
        case restored
    }

    let kind: Kind
    let from: VoiceRecognitionMode
    let to: VoiceRecognitionMode
    /// `nil` for `.restored`: the reason to return is always the same — it works again.
    let reason: VoiceModeSwitchReason?
    let date: Date
}

/// Decides whether the selected recognition method must change by itself. A PURE type.
///
/// The screen used to keep an unavailable method selected as a grey circle: the key was deleted,
/// "Insert all at once" stayed checked, and the next hotkey press ended in "the cloud needs a
/// key". Switching by itself is right only toward a method that REALLY works — otherwise the
/// message "switched to a working one" lies — and only away from a method that really doesn't:
/// no network, a download in progress or a failed load are passing states, not "unavailable".
///
/// "On this Mac" is never a method to leave: if the person chose the local model, nothing goes
/// to the cloud and recognition is local; if they chose a cloud method, the local model isn't
/// needed. Without the model the press downloads it and says so.
enum VoiceModeFallback {

    enum Decision: Equatable {
        /// Nothing to change.
        case keep
        /// The current method doesn't work — move to a working one.
        case switchTo(VoiceRecognitionMode, because: VoiceModeSwitchReason)
        /// The person's own choice works again — go back to it.
        case restore(VoiceRecognitionMode)
        /// The current method doesn't work and there is nothing to move to. Nothing is switched
        /// (a "switch" into another dead method would be a lie); the screen names both ways out.
        case stuck
    }

    /// - Parameters:
    ///   - current: the stored method.
    ///   - chosen: the method the person picked themselves (`chosen(stored:current:lastSwitchTarget:)`).
    static func decide(current: VoiceRecognitionMode,
                       chosen: VoiceRecognitionMode,
                       availability: VoiceModeAvailability) -> Decision {
        guard availability.keysKnown else { return .keep }
        if chosen != current, works(chosen, availability) { return .restore(chosen) }
        guard let reason = whyNotWorking(current, availability) else {
            return .keep
        }
        guard let target = replacement(for: current, availability) else { return .stuck }
        return .switchTo(target, because: reason)
    }

    /// The person's choice. The stored mode differs from it only because WE switched — if it
    /// differs for another reason (settings import wrote a mode), that new mode is the choice.
    static func chosen(stored: VoiceRecognitionMode?,
                       current: VoiceRecognitionMode,
                       lastSwitchTarget: VoiceRecognitionMode?) -> VoiceRecognitionMode {
        guard let stored, stored != current else { return current }
        return current == lastSwitchTarget ? stored : current
    }

    /// Can the method be a TARGET: switching to it gives a working dictation.
    static func works(_ mode: VoiceRecognitionMode, _ a: VoiceModeAvailability) -> Bool {
        switch mode {
        case .cloudBatch: return a.hasRecognitionKey
        case .cloudLive:  return liveProblem(a) == nil
        case .onDevice:   return a.localModel == .usable
        }
    }

    /// Why the CURRENT method must be left; `nil` = it stays. Narrower than `!works`: the local
    /// model while missing, downloading or after a failure doesn't work, but is never left.
    private static func whyNotWorking(_ mode: VoiceRecognitionMode,
                                      _ a: VoiceModeAvailability) -> VoiceModeSwitchReason? {
        switch mode {
        case .cloudBatch: return a.hasRecognitionKey ? nil : .noRecognitionKey
        case .cloudLive:  return liveProblem(a)
        case .onDevice:   return nil
        }
    }

    /// Same checks as `VoiceToTextManager.shouldUseRealtime`, in the same order.
    private static func liveProblem(_ a: VoiceModeAvailability) -> VoiceModeSwitchReason? {
        if !a.hasRecognitionKey { return .noRecognitionKey }
        if !a.recognitionKeyIsOpenAI { return .liveNeedsOpenAI }
        return nil
    }

    /// Where to go, nearest first: live typing falls back to the same cloud without streaming,
    /// the cloud — to this Mac. Local goes nowhere: it is never left.
    private static func replacement(for mode: VoiceRecognitionMode,
                                    _ a: VoiceModeAvailability) -> VoiceRecognitionMode? {
        let order: [VoiceRecognitionMode]
        switch mode {
        case .cloudLive:  order = [.cloudBatch, .onDevice]
        case .cloudBatch: order = [.onDevice]
        case .onDevice:   order = []
        }
        return order.first { works($0, a) }
    }
}
