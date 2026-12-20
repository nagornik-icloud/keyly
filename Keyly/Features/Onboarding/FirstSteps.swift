import Foundation

/// One item of the "First steps" card on Overview and of the wizard's summary step.
enum FirstStep: CaseIterable {
    case layout  // the layout switch has been tried once
    case voice   // dictation can work with the chosen recognition method
    case aiKey   // an AI key exists, so typo fixing and custom commands can run
}

/// What the first steps are decided from — plain values, so the rules are testable.
struct FirstStepsInput {
    var layoutTried: Bool
    var voiceIsLocal: Bool
    var localModelReady: Bool
    var hasRecognitionKey: Bool
    var hasAnyAIKey: Bool
    /// Voice switched off on purpose: asking for half a gigabyte of model or a recognition key for a
    /// feature the person turned off would be nagging, not a step.
    var voiceEnabled: Bool = true
    /// Recognition is set up but macOS keeps the microphone closed: the step is done, yet its line
    /// must not say "ready" — the Readiness card below asks for the microphone (20.12.2026).
    var micMissing: Bool = false
}

/// "First steps" logic — PURE, no UI or system calls. The Overview card and the wizard summary
/// read the same answer, so "what is left" never disagrees between the two.
enum FirstSteps {

    /// The steps that apply at all, in `FirstStep.allCases` order — done or not. The "N / M" counter.
    static func steps(_ i: FirstStepsInput) -> [FirstStep] {
        FirstStep.allCases.filter { $0 != .voice || i.voiceEnabled }
    }

    /// Steps not done yet, in `FirstStep.allCases` order. Empty — the card is not shown.
    static func remaining(_ i: FirstStepsInput) -> [FirstStep] {
        steps(i).filter { !isDone($0, i) }
    }

    static func isDone(_ step: FirstStep, _ i: FirstStepsInput) -> Bool {
        switch step {
        case .layout: return i.layoutTried
        // By method only: local recognition never needs a key, cloud never
        // needs the model — offering the other one would be a wrong way out.
        case .voice: return i.voiceIsLocal ? i.localModelReady : i.hasRecognitionKey
        case .aiKey: return i.hasAnyAIKey
        }
    }

    /// The Overview card: until everything is done or the person hid it. While the keychain has not
    /// been read the key steps are unknown, not missing — "Add key" there would be a false alarm to
    /// someone whose keys simply have not loaded yet.
    static func showsCard(_ i: FirstStepsInput, hidden: Bool, keysUnknown: Bool) -> Bool {
        !hidden && !keysUnknown && !remaining(i).isEmpty
    }

    /// Everything done for the first time: the card retires for good, as if hidden. A step undone
    /// later (a key deleted) does not bring it back — a breakage is told by "Readiness", something
    /// missing by the "Features" rows. Only on a KNOWN key list: an unread or unreadable Keychain
    /// would retire it on keys that merely did not load.
    static func retiresCard(_ i: FirstStepsInput, hidden: Bool, keysKnown: Bool) -> Bool {
        !hidden && keysKnown && remaining(i).isEmpty
    }

    /// The stored flag appeared only in this version: someone who already switched layouts
    /// before the update must not be told to "try" it, so the usage counter counts as proof.
    static func layoutTried(flag: Bool, layoutSwitches: Int) -> Bool {
        flag || layoutSwitches > 0
    }
}
