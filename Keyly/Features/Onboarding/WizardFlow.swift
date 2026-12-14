import Foundation

/// The welcome guide's steps — four: access, voice, keys, summary. Each shortcut is tried right
/// on its step, with the AI key (or "Later") offered there too.
enum WizardStep: String, CaseIterable, Codable {
    case access   // what Keyly does, then Accessibility + microphone
    case voice    // where speech is recognised: the local model (download now) or the cloud (key or later)
    case keys     // the three main shortcuts, each tried right away
    case summary  // what works and what is left, launch at login, what else
}

/// Wizard navigation logic — PURE, no UI or system calls.
///
/// It's easy to get this wrong silently: "Next" on the permissions step must stay blocked until
/// the required permission is granted, and such a bug doesn't crash — it just lets the user
/// through, and the app then stays silent because it lacks permissions. So the rules live here
/// and are covered by tests.
enum WizardFlow {

    /// Step order. Always all four: the old conditional "Model" step is part of "Voice" now, so the
    /// count never changes under the person.
    static let steps: [WizardStep] = WizardStep.allCases

    /// Whether the user can move forward from the step.
    ///
    /// ONLY Accessibility blocks. Without it no text feature works — the app would be dead
    /// entirely. The microphone must not block: only dictation needs it, and someone who doesn't
    /// need dictation would be stuck in the guide forever.
    static func canAdvance(from step: WizardStep, accessibilityGranted: Bool) -> Bool {
        switch step {
        case .access: return accessibilityGranted
        case .voice, .keys, .summary: return true
        }
    }

    /// Next step. `nil` — the guide is finished.
    static func next(after step: WizardStep) -> WizardStep? {
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return nil }
        return steps[index + 1]
    }

    static func previous(before step: WizardStep) -> WizardStep? {
        guard let index = steps.firstIndex(of: step), index > 0 else { return nil }
        return steps[index - 1]
    }

    /// Step number for the "Step 2 of 4" line.
    static func position(of step: WizardStep) -> (index: Int, total: Int) {
        (index: (steps.firstIndex(of: step) ?? 0) + 1, total: steps.count)
    }
}

// MARK: - Try-outs on the "Keys" step

/// The three shortcuts the guide lets the person try right away.
enum WizardTryOut: CaseIterable {
    case layout, errorFix, voice
}

/// Why a try-out can't work right now. Each case has its own honest line on screen:
/// a field that silently does nothing reads as a broken product, not as an unfinished setup.
enum WizardTryOutBlocker: Equatable {
    /// No Accessibility — no shortcut works at all. One line for all three rows.
    case noAccessibility
    /// Accessibility is granted but macOS applies it only after a restart. One line for all three.
    case needsRestart
    /// Accessibility works, yet macOS strips key presses from the tap: Keyly's Input Monitoring
    /// entry is off or belongs to an older build (`EventTapGrant`). One line for all three.
    case keysStripped
    /// The feature is switched off (a re-run from Settings): its shortcut does nothing.
    case featureOff
    /// The row's shortcut was cleared: there is nothing to press.
    case noShortcut
    /// Typo correction without an API key.
    case noAIKey
    /// Dictation without microphone access.
    case noMicrophone
    /// "Local model" chosen and the model can't recognise yet: not downloaded (put off), downloading
    /// or failed — the model row itself says which.
    case localModel
    /// A cloud method without a recognition key.
    case noRecognitionKey
    /// "Type while speaking" with a recognition key that isn't OpenAI.
    case liveNeedsOpenAI
}

/// What the try-outs depend on — plain values, so every state of the table is testable.
struct WizardTryOutState: Equatable {
    var accessibilityGranted: Bool
    var needsRestart: Bool
    /// The tap is alive but receives no key presses (`HotKeyManager.keysStrippedBySystem`).
    var keysStripped: Bool = false
    var microphoneGranted: Bool
    var mode: VoiceRecognitionMode
    /// The local model can recognise now (files on disk or loaded).
    var localModelUsable: Bool
    /// The key list is real. While it is still unknown (being read from the Keychain, a demo run)
    /// no "no key" is claimed: telling someone with a key to add one is the worse mistake.
    var keysKnown: Bool
    var hasErrorFixKey: Bool
    var hasRecognitionKey: Bool
    var recognitionKeyIsOpenAI: Bool
    /// Features switched off by hand. A newcomer has none; a re-run may.
    var switchedOff: Set<WizardTryOut> = []
}

extension WizardFlow {

    /// The blocker shared by all three rows — said once, above them, not three times.
    static func sharedBlocker(_ s: WizardTryOutState) -> WizardTryOutBlocker? {
        if !s.accessibilityGranted { return .noAccessibility }
        if s.needsRestart { return .needsRestart }
        if s.keysStripped { return .keysStripped }
        return nil
    }

    /// The row's own blocker. A feature switched off comes first, then the shortcut — without it
    /// there is nothing to press — then what the feature itself needs. For dictation the
    /// microphone goes before the method: it blocks every method, and a download keeps running
    /// while the person grants it.
    static func rowBlocker(_ tryOut: WizardTryOut, shortcutSet: Bool,
                           _ s: WizardTryOutState) -> WizardTryOutBlocker? {
        if s.switchedOff.contains(tryOut) { return .featureOff }
        guard shortcutSet else { return .noShortcut }
        switch tryOut {
        case .layout:
            return nil
        case .errorFix:
            return s.keysKnown && !s.hasErrorFixKey ? .noAIKey : nil
        case .voice:
            if !s.microphoneGranted { return .noMicrophone }
            return voiceMethodBlocker(s)
        }
    }

    /// What the chosen recognition method still lacks — by the method ONLY. A local pick sends
    /// nothing to the cloud and a cloud pick doesn't need the local model, so local never asks for a
    /// key and the cloud never for the model.
    static func voiceMethodBlocker(_ s: WizardTryOutState) -> WizardTryOutBlocker? {
        switch s.mode {
        case .onDevice:
            return s.localModelUsable ? nil : .localModel
        case .cloudBatch:
            return !s.keysKnown || s.hasRecognitionKey ? nil : .noRecognitionKey
        case .cloudLive:
            guard s.keysKnown else { return nil }
            if !s.hasRecognitionKey { return .noRecognitionKey }
            return s.recognitionKeyIsOpenAI ? nil : .liveNeedsOpenAI
        }
    }
}
