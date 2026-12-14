import Combine
import Foundation

/// Dictation try-out on the settings screen.
///
/// Three modules out of four had a try-out, voice didn't, although it has the most failure points:
/// microphone permission, selected device, downloaded model, key. The only way to check that it all
/// fits together was to switch to another window and press the hotkey blindly — so setup ended with
/// nothing, and the first failure looked like "the product doesn't work".
///
/// The try-out shows the text THE WAY DICTATION WOULD INSERT IT: recognition, then text processing
/// at the selected level, with the same key and model (`TextPolishTarget.forVoice()`). It used to
/// show the raw recognition only — and then the try-out answered a different question from the
/// one the person was asking: they picked "Tidy up", pressed the button and saw no difference.
/// On "As spoken" no request is made, same as in dictation.
@MainActor
final class VoicePreview: ObservableObject {

    enum State: Equatable {
        case idle
        case recording
        case transcribing
        /// Recognised, the processing request is running.
        case polishing
        /// The text, and — when processing was asked for but didn't happen — why it is raw.
        case done(String, note: String?)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    /// Its own recorder and ITS OWN file: the try-out must not be mixed with real dictation — that one
    /// has the badge, timer, insertion into another app's field and undo. A shared recording path would
    /// mean the try-out's `deleteFile()` erases what the user has already dictated.
    private let recorder = VoiceRecorder(fileName: "keyly-preview-recording.m4a")
    private let cloud = TranscriptionService()

    /// Lock of the current operation. The try-out is a microphone operation just like dictation and
    /// must go through the SHARED mechanism: a private "is the manager busy" check covered only one
    /// side (the try-out saw dictation, dictation didn't see the try-out).
    private var operationToken: OperationGate.Token?

    var isRecording: Bool { state == .recording }

    /// Start or stop with a single button, like the voice hotkey itself.
    func toggle() {
        switch state {
        case .recording: Task { await stopAndRecognise() }
        default:         start()
        }
    }

    private func start() {
        // The lock is shared with dictation, layout switching and typo fixing: two operations on one
        // microphone and one clipboard aren't "slower", they corrupt each other's result.
        // `begin` shows the refusal badge itself, but the settings screen also needs a line —
        // the user is looking at the button, not at the menu bar.
        guard let token = OperationGate.begin(.voice) else {
            state = .failed("module.tryOut.voice.busy".loc)
            return
        }
        operationToken = token
        // Esc aborts the try-out like any other operation.
        token.onCancel = { [weak self] in
            guard let self else { return }
            switch self.state {
            case .recording:
                self.recorder.stop()
                self.recorder.deleteFile()
                self.state = .idle
                self.releaseToken()
                Log.info(.voice, "Проба голоса: отменена по Esc")
            case .transcribing, .polishing:
                // The request keeps running until it answers (up to a minute), and its result is
                // dropped by the `cancelledNow()` checks after each await. The screen must not say
                // "Polishing…" next to the "Cancelled" badge meanwhile. The lock stays held until
                // then: releasing it now would let a new operation start and the old answer land in it.
                self.state = .idle
            default:
                break
            }
        }
        do {
            try recorder.start()
            state = .recording
            Log.info(.voice, "Проба голоса: запись начата")
        } catch let failure as VoiceRecorder.StartFailure {
            state = .failed(reason(for: failure))
            releaseToken()
            Log.warn(.voice, "Проба голоса: запись не началась (\(failure))")
        } catch {
            state = .failed("module.tryOut.failed".loc)
            releaseToken()
            Log.warn(.voice, "Проба голоса: запись не началась (\(LogSanitizer.sanitize(error.localizedDescription)))")
        }
    }

    private func releaseToken() {
        operationToken?.release()
        operationToken = nil
    }

    private func stopAndRecognise() async {
        recorder.stop()
        state = .transcribing
        let url = recorder.tempAudioURL
        // Hold the lock until recognition AND processing are DONE: while a request is running,
        // dictation must not start — it would grab the microphone and overwrite the state underneath.
        defer { recorder.deleteFile(); releaseToken() }

        let recognition = await recognise(url: url)
        // Esc while recognising: the "Cancelled" badge was shown, so no result may appear after it.
        if OperationGate.cancelledNow() {
            state = .idle
            Log.info(.voice, "Проба голоса: отменена по Esc во время распознавания")
            return
        }
        let text: String?
        switch recognition {
        case .refused(let reason):
            // The cloud's own reason — key, network, balance — not "check the microphone".
            state = .failed(reason)
            return
        case .heard(let heard):
            text = heard
        }
        // An empty result is not a failure but "didn't catch that": the same handling as the main
        // path. The user needs to tell "didn't hear" from "broke".
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            state = .failed("module.tryOut.voice.nothing".loc)
            return
        }
        Log.info(.voice, "Проба голоса: распознано \(text.count) симв.")  // the text itself is NOT logged (privacy)

        // "As spoken" makes no request — neither here nor in dictation.
        let level = TextPolisher.level
        guard level.requiresLLM else {
            state = .done(text, note: nil)
            return
        }
        state = .polishing
        // The OUTCOME, not `apply`: `apply` announces a failure with a toast by the menu bar, and the
        // try-out says it in its own result block — the same message twice in two places.
        let outcome = await TextPolisher.outcome(for: text, level: level, target: .forVoice())
        // Esc while processing: same rule as during recognition — no result after "Cancelled".
        if OperationGate.cancelledNow() {
            state = .idle
            Log.info(.voice, "Проба голоса: отменена по Esc во время обработки")
            return
        }
        state = .done(outcome.text(original: text), note: outcome.shortfall.map(note(for:)))
    }

    private enum Recognition {
        /// The text; `nil` or empty — nothing was heard.
        case heard(String?)
        /// The service refused — the person-facing reason.
        case refused(String)
    }

    /// Recognize THE SAME way that is selected on screen — otherwise the try-out would test
    /// something other than what the user actually uses.
    private func recognise(url: URL) async -> Recognition {
        let mode = VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
        if mode == .onDevice {
            return .heard(await LocalTranscriber.shared.transcribe(url: url)?.text)
        }
        do {
            return .heard(try await cloud.transcribe(url: url))
        } catch {
            Log.warn(.voice, "Проба голоса: облако отказало (\(LogSanitizer.sanitize(error.localizedDescription)))")
            // The same reading as the dictation toasts (`TranscriptionService.userMessage`): a dead
            // key, no network or an empty balance used to come out as "Nothing was heard — check
            // the microphone", and the person went to fix the wrong thing.
            let provider = APIKeyStore.shared.currentSelection(for: .voiceToText).provider
            return .refused(TranscriptionService.userMessage(for: error, provider: provider))
        }
    }

    /// Why the shown text is raw. Three different fixes, so three different lines: a key is added
    /// on this screen, a failed request is the network or the provider, and a model that answered
    /// instead of editing is the product protecting the person's own words.
    private func note(for shortfall: TextPolishOutcome.Shortfall) -> String {
        switch shortfall {
        case .noKey:    return "module.tryOut.voice.polish.noKey".loc
        case .failed:   return "module.tryOut.voice.polish.failed".loc
        case .answered: return "module.tryOut.voice.polish.answered".loc
        }
    }

    private func reason(for failure: VoiceRecorder.StartFailure) -> String {
        switch failure {
        case .permissionUnknown, .notPermitted: return "module.tryOut.voice.noMic".loc
        case .deviceUnavailable:                return "module.tryOut.voice.nothing".loc
        }
    }
}
