import Foundation

/// A badge line together with its look and its time on screen — chosen by what the line MEANS,
/// once, here; a call site names only the message.
///
/// The look used to be picked at each call site next to the text, and the same meaning came out
/// three ways: "Cancelled" and "Nothing to undo" showed green as "done", "The model is downloading —
/// 42 %" yellow as "failed". With the look inside the message a caller cannot
/// pick another one.
struct BadgeMessage: Equatable {
    let text: String
    let kind: BadgeView.Kind
    let duration: TimeInterval

    /// What was asked happened.
    static func done(_ text: String) -> BadgeMessage {
        BadgeMessage(text: text, kind: .info, duration: shortDuration)
    }
    /// Didn't do what was asked, and says why. Stays longer: the reason has to be read.
    static func failed(_ text: String) -> BadgeMessage {
        BadgeMessage(text: text, kind: .warning, duration: 5.0)
    }
    /// Nothing done and nothing wrong: cancelled on purpose, or there was nothing to act on.
    /// Neither green "done" (nothing was) nor yellow "failed" (the person did nothing wrong).
    static func neutral(_ text: String) -> BadgeMessage {
        BadgeMessage(text: text, kind: .neutral, duration: shortDuration)
    }
    /// An operation under way that its caller takes down when it ends (`hideBadge(onlyIf:)`).
    /// The 30 s are only the ceiling for a feature that crashed and forgot to.
    static func working(_ text: String) -> BadgeMessage {
        BadgeMessage(text: text, kind: .progress, duration: 30.0)
    }
    /// Work that goes on with no badge following it (a download): the "working" look with the
    /// short life — nothing takes it down, and 30 s would leave a frozen "42 %" on screen.
    static func workingNote(_ text: String) -> BadgeMessage {
        BadgeMessage(text: text, kind: .progress, duration: shortDuration)
    }

    /// A short line's time on screen. Also the window in which a second Esc closes the "Cancelled"
    /// badge (`EscSwallowPolicy`).
    static let shortDuration: TimeInterval = 2.5
}

/// Badge texts — in ONE place and without UI dependencies, so the "short line" contract
/// is checked by a unit test, not only by a runtime log.
///
/// Why it matters: a badge physically fits one line, and a copy edit or localization
/// (RU→DE adds 20–30 %) silently eats the tail — and the status turns into a stub cut mid-word.
/// The contract is checked against the SHIPPED catalog (`StringCatalogTests.badgeStringsFitInEveryLanguage`)
/// — for all languages at once, not against the constants here.
///
/// Each line carries its look (`BadgeMessage`): done, failed, neutral, working — the table is this
/// file.
enum BadgeText {

    /// Length ceiling. Matched to the plate width: ~7.8 pt per character against a 320 pt ceiling.
    static let maxCharacters = 34

    // Refusals
    /// The focus is not a field. The text names the next step ("click into one"): "No text field"
    /// alone was a dead end — click again, select text, switch apps?
    static var noTextField: BadgeMessage { .failed("badge.noTextField".loc) }
    /// The app shows the system no field and the typing echo didn't prove one. Said from Keyly's
    /// side ("can't see"), because the user may be typing in a field right now: "no text field"
    /// there read as "Keyly doesn't work in my app" and was simply untrue.
    static var fieldUnseen: BadgeMessage { .failed("badge.fieldUnseen".loc) }
    static var noFieldBuffered: BadgeMessage { .failed("badge.noFieldBuffered".loc) }
    static var secureField: BadgeMessage { .failed("badge.secureField".loc) }
    static var secureBuffered: BadgeMessage { .failed("badge.secureBuffered".loc) }
    static var secureTyping: BadgeMessage { .failed("badge.secureTyping".loc) }
    /// Live dictation: the cursor left the field where it started. Typing stops (words would land in
    /// the wrong place), and the whole dictation goes to the clipboard on stop — the second badge says so.
    static var focusLeftTyping: BadgeMessage { .failed("badge.focusLeftTyping".loc) }
    static var focusLeftBuffered: BadgeMessage { .failed("badge.focusLeftBuffered".loc) }
    /// A STUCK system mode, not a real password field. A separate text is required: a silent
    /// refusal in this case reads as "Keyly is broken", and the user won't guess that the fix
    /// is restarting the browser, not the app.
    static var secureStuck: BadgeMessage { .failed("badge.secureStuck".loc) }
    static var readFailed: BadgeMessage { .failed("badge.readFailed".loc) }
    /// Typo fixing in a terminal: there is no selection to replace there, ⌘V would type the
    /// model's answer into the command line. Its own text — "no text field" would be a lie.
    static var errorFixInTerminal: BadgeMessage { .failed("badge.errorFixInTerminal".loc) }
    /// The hotkey came while a menu was open. The field under the menu may be real, so
    /// "no text field" would be a lie; the honest answer is that nothing was touched.
    static var menuOpen: BadgeMessage { .failed("badge.menuOpen".loc) }

    /// The one answer to a field-gate refusal, shared by layout switching and typo fixing.
    static func refusal(_ reason: InputFieldGate.Refusal) -> BadgeMessage {
        switch reason {
        case .menuOpen:    return menuOpen
        case .noField:     return noTextField
        case .fieldUnseen: return fieldUnseen
        case .terminal:    return errorFixInTerminal
        }
    }
    /// Text post-processing failed (network, provider). "No key" is not a badge any more: it is the
    /// shared missing-key toast whose click opens the key sheet (`MissingKeyPresenting`).
    static var polishFailed: BadgeMessage { .failed("badge.polishFailed".loc) }
    /// The model returned an ANSWER to the text instead of the text itself, and `TextPolishGuard`
    /// blocked it. A separate wording rather than a generic "failed": the cause is different and
    /// is fixed differently — it's not the network or the key. An indistinguishable message
    /// wouldn't let the user see that the product worked correctly and protected their text.
    static var polishAnswered: BadgeMessage { .failed("badge.polishAnswered".loc) }
    /// The module's result went to the clipboard, not into the field. Saying so is mandatory:
    /// the user expects text on screen and, not finding it, thinks the module didn't work.
    static var resultCopied: BadgeMessage { .done("badge.resultCopied".loc) }
    static var resultBuffered: BadgeMessage { .failed("badge.resultBuffered".loc) }
    /// The "selection" source has nothing to take. A separate text from "no field": the cause is
    /// different and so is the fix — select text, not place the cursor.
    static var nothingToProcess: BadgeMessage { .failed("badge.nothingToProcess".loc) }
    /// A custom module with an empty instruction. Refused before anything is copied or sent: the
    /// model would get bare text with no task, and the answer would still be paid for.
    static var emptyInstruction: BadgeMessage { .failed("badge.emptyInstruction".loc) }

    // Recording refusals. They used to go only to the log — from outside they looked like "nothing
    // happened", and there was no way to tell "broke" from "didn't catch that".
    //
    // Rule for these strings: the badge can't be clicked and lives 5 seconds, so the text is the ONLY
    // carrier of the next step. Claim only what the code actually knows: `record()` doesn't
    // distinguish "busy" from "disconnected", so the text doesn't name a cause either.
    static var micDenied: BadgeMessage { .failed("badge.micDenied".loc) }
    static var micUnavailable: BadgeMessage { .failed("badge.micUnavailable".loc) }
    static var recordFailed: BadgeMessage { .failed("badge.recordFailed".loc) }
    static var nothingHeard: BadgeMessage { .failed("badge.nothingHeard".loc) }

    /// Local recognition refused after the recording: the files are there, the model gave nothing.
    /// Going to the cloud instead is forbidden: it changes the data route without consent. The
    /// answers to a press without the model (downloading, retry in N s, no network, didn't start)
    /// are chosen by `LocalModelWording.notice(for:)` — one home for all of them.
    static var localModelFailed: BadgeMessage { .failed("badge.localModelFailed".loc) }
    /// The hotkey's short answer while the local model can't record, or `nil` when the answer is
    /// not a badge. The LINE is `LocalModelWording`'s; the look is by meaning: a download under way
    /// is work in progress ("The model is downloading — 42 %" is not a failure), the rest refuse.
    static func localModel(_ outcome: LocalModelPress.Outcome) -> BadgeMessage? {
        guard case .badge(let key, let number) = LocalModelWording.notice(for: outcome) else { return nil }
        let text = number.map { key.loc($0) } ?? key.loc
        if case .downloading = outcome { return .workingNote(text) }
        return .failed(text)
    }
    /// The selected input stopped delivering a signal. Say so instead of stopping silently:
    /// otherwise the recording cut-off looks like a random product failure.
    static var inputLost: BadgeMessage { .failed("badge.inputLost".loc) }
    /// Microphone permission is there but there is no stream: macOS answered `.authorized` and
    /// didn't let us access the device. The text leads to Privacy settings instead of talking about the headset.
    static var micNoSignal: BadgeMessage { .failed("badge.micNoSignal".loc) }
    /// No network. A separate text from "failed": nothing in the product fixes it, and the user
    /// needs to know it's not about the key or the settings.
    static var offline: BadgeMessage { .failed("badge.offline".loc) }
    /// A shortcut pressed while the Keychain is still being read (macOS asking for its password):
    /// not "no key" — the key may well be there, it just hasn't loaded.
    static var keysLoading: BadgeMessage { .neutral("badge.keysLoading".loc) }
    /// The launcher target didn't open. Success stays silent — it is self-evident, but a refusal
    /// without a message is indistinguishable from a hotkey that didn't fire.
    static var launchFailed: BadgeMessage { .failed("badge.launchFailed".loc) }

    // Undo. A refusal must name the REASON: "didn't work" without an explanation reads as
    // a breakage, while here the app is precisely protecting the user's text.
    static var undoNothing: BadgeMessage { .neutral("badge.undoNothing".loc) }
    static var undoExpired: BadgeMessage { .failed("badge.undoExpired".loc) }
    static var undoChanged: BadgeMessage { .failed("badge.undoChanged".loc) }

    // Operation lock.
    static var alreadyBusy: BadgeMessage { .failed("badge.alreadyBusy".loc) }
    static var cancelled: BadgeMessage { .neutral("badge.cancelled".loc) }
    /// Esc during the background polish after live typing: the typed text STAYS in the field.
    /// A plain "Cancelled" there reads as "nothing was inserted", and the user retypes what is
    /// already on screen.
    static var polishCancelled: BadgeMessage { .neutral("badge.polishCancelled".loc) }

    // Progress
    static var fixing: BadgeMessage { .working("badge.fixing".loc) }
    static var noErrorsFound: BadgeMessage { .done("badge.noErrorsFound".loc) }

}
