import AppKit
import AVFoundation
import Foundation

@MainActor
protocol VoiceTimerPresenting: AnyObject {
    func showVoiceTimer(_ text: String)
    func hideVoiceTimer()
    /// Removes the menu bar icon entirely — for the duration of dictation.
    func hideMenuBarIcon()
    /// Brings the icon back — when dictation is finished.
    func restoreMenuBarIcon()
}

@MainActor
protocol VoiceRecordingOverlayPresenting: AnyObject {
    func showVoiceRecordingOverlay(elapsedProvider: @escaping () -> Int,
                                   onCancel: @escaping () -> Void,
                                   placement: VoiceIndicatorPlacement)
    /// Recording stopped, recognition in progress. The badge STAYS and changes its look.
    func markVoiceOverlayProcessing()
    /// Text inserted and left on the clipboard: show it, then the plate hides by itself.
    @discardableResult
    func markVoiceOverlayCopied() -> Bool
    func hideVoiceRecordingOverlay()
}

@MainActor
protocol VoiceErrorToastPresenting: AnyObject {
    func showVoiceErrorToast(message: String)
    /// A voice failure whose fix place is known — a click opens it (`FixPlace`).
    func showVoiceErrorToast(message: String, fix: FixPlace)
    /// A toast with its OWN action. The generic handler opens Keyly settings, but a busy
    /// microphone is fixed in the system sound settings — sending the user to the wrong
    /// place is worse than not sending them anywhere.
    func showVoiceErrorToast(message: String, actionTitle: String, action: @escaping () -> Void)
    /// `kind` picks the status color from the one table of badges and toasts: `.progress` for
    /// "working on it" (another key is being tried, the model is downloading), `.info` for news.
    func showVoiceInfoToast(message: String, kind: BadgeView.Kind)
}

extension VoiceErrorToastPresenting {
    func showVoiceInfoToast(message: String) {
        showVoiceInfoToast(message: message, kind: .info)
    }
}

/// Coordinates recording, transcription and inserting the result.
@MainActor
final class VoiceToTextManager: NSObject {
    static let shared = VoiceToTextManager()

    weak var statusPresenter: VoiceTimerPresenting?
    weak var statusAnimator: MenuBarAnimating?
    weak var overlayPresenter: VoiceRecordingOverlayPresenting?
    weak var realtimeIndicatorPresenter: RealtimeIndicatorPresenting?
    weak var badgePresenter: BadgePresenting?
    /// "Needs an API key" — the shared toast whose click opens the key sheet on the voice screen.
    /// Voice used to raise a modal `NSAlert` here (in the middle of typing in another app, taking
    /// the focus) or a badge with no way out, while every other feature already had the toast.
    weak var missingKeyPresenter: MissingKeyPresenting?
    weak var errorToastPresenter: VoiceErrorToastPresenting? {
        didSet { transcriptionService.errorToastPresenter = errorToastPresenter }
    }
    /// Where a click on a local model toast leads: the voice screen, where the model row lives.
    var onOpenVoiceScreen: (() -> Void)?

    private let recorder = VoiceRecorder()
    private let transcriptionService = TranscriptionService()
    private var isTranscribing: Bool { transcribingHolders > 0 }
    /// A count, not a flag: when the channel breaks during the wait for the last words, the stop and
    /// the whole-recording fallback overlap, and the stop ending first must not call it finished.
    private var transcribingHolders = 0
    private var startDate: Date?
    private var recordingTimer: Timer?
    private var focusSnapshot: FocusSnapshot?
    private var realtimeSession: RealtimeVoiceSession?
    /// What live dictation typed into the start field and what it could not (the cursor left).
    /// Backspace counts come from `typed`; after the cursor leaves, the field is never edited again.
    private var liveLedger = LiveTypingLedger()
    /// The recording is stopped and the last words are still being typed (`stopRealtimeAndPaste`).
    private var isCollectingTail = false
    /// How long the stop waits for them; with `lastPieceSeconds` — a second and a half at most.
    /// They usually take well under a second.
    private static let tailLimit = 1.4
    /// The microphone hands sound over in pieces of up to 0.1 s: stopping at the very press would
    /// cut the end of a word off.
    private static let lastPieceSeconds = 0.1
    /// Live typing already fell back to "insert all at once" and said so in this session. The
    /// fallback used to be silent: a broken live stream went unnoticed until someone happened to
    /// notice it. Once per session, not on every dictation: if the stream
    /// stays broken, a toast after each phrase would be noise; every fallback is still logged.
    private var liveFallbackAnnounced = false
    /// A press is waiting for the Keychain read (`waitForKeysThenStart`).
    private var startWaitsForKeys = false

    /// Background polish task: after dictation stops, names/terms are fixed in the background.
    private var polishTask: Task<Void, Never>?

    private struct FocusSnapshot {
        let app: NSRunningApplication?
        let element: AXUIElement
    }

    override private init() {
        super.init()
    }

    // MARK: - Public

    /// Whether real dictation is in progress. Needed by the level monitor on the settings screen:
    /// two open captures of one microphone cause a device failure or a silent track in one of them.
    var isDictating: Bool { recorder.isRecording || isTranscribing || realtimeSession != nil }

    func startSession() {
        if isTranscribing { return }
        // Pressing the hotkey again during an active session means stop.
        if stopRunningSession() { return }
        // A method that stopped working (key deleted, key swapped for a non-OpenAI one) is switched
        // to a working one HERE too, before the refusal check reads it: the observer reacts with a
        // short delay, and the hotkey may come first.
        VoiceModeReconciler.shared.reconcile()
        // A cloud method pressed right after launch, before the Keychain answered: the key list is
        // "not read", and the refusal below would call that "no key". Wait for the read a moment
        // and press again; a second press meanwhile drops the wait.
        if recognitionMode != .onDevice, APIKeyStore.shared.keysLoading {
            waitForKeysThenStart()
            return
        }
        // Refuse BEFORE recording, not after. The user used to learn the reason only after
        // speaking the phrase: recording ran, the microphone was on, and only at recognition
        // did it turn out the model wasn't downloaded. What is known in advance must be
        // checked in advance.
        if let refusal = refusalBeforeRecording() {
            if case .badge(let message) = refusal { badgePresenter?.showBadge(message) }
            return
        }

        // Hold the lock for the WHOLE dictation, not just recognition. The side effect is
        // intentional: the lock also enables the global Esc, which is what provides
        // "cancel recording with Esc" — no second mechanism is needed for that.
        guard let token = OperationGate.begin(.voice) else { return }
        token.onCancel = { [weak self] in self?.cancelRecordingSession() }
        operationToken = token
        // The settings screen may hold the microphone for the live level indicator — yield it
        // to dictation. A check on the monitor's side is not enough: it looks at busyness only
        // when it starts, and the user opens that section BEFORE pressing the hotkey.
        InputLevelMonitor.shared.suspendForDictation()

        startDate = Date()
        focusSnapshot = captureFocusSnapshot()
        startTimer()

        if shouldUseRealtime() {
            startRealtimeSession()
        } else {
            startFileSession()
        }
    }

    /// Ends a running dictation and inserts what was said — the second press.
    /// Returns whether there was one to end.
    private func stopRunningSession() -> Bool {
        if recorder.isRecording {
            Task { await stopAndTranscribe() }
            return true
        }
        if realtimeSession != nil {
            Task { await stopRealtimeAndPaste() }
            return true
        }
        return false
    }

    /// The press waits up to two seconds for the Keychain read, then records — or says the keys are
    /// still loading. It never records later than that: someone typing the Keychain password would
    /// find the microphone on long after they pressed.
    private func waitForKeysThenStart() {
        guard !startWaitsForKeys else {
            startWaitsForKeys = false
            return
        }
        startWaitsForKeys = true
        Task { [weak self] in
            let ready = await APIKeyStore.shared.keysReady()
            guard let self, self.startWaitsForKeys else { return }
            self.startWaitsForKeys = false
            if ready {
                self.startSession()
            } else {
                Log.warn(.voice, "VoiceToText: запись не начата — связка ключей ещё читается")
                self.badgePresenter?.showBadge(BadgeText.keysLoading)
            }
        }
    }

    /// Why a press does not record.
    private enum PressRefusal {
        /// Say it with this badge.
        case badge(BadgeMessage)
        /// Already told another way (a toast with the longer message) — a badge on top would say
        /// it twice.
        case told
    }

    /// Why recording must NOT start. `nil` means it may.
    ///
    /// Checks what is known BEFORE the first word: whether the local model is downloaded, whether
    /// a download is in progress, whether cloud mode has a key. None of this changes during
    /// recording, and finding out afterwards wastes the user's time.
    private func refusalBeforeRecording() -> PressRefusal? {
        let hasKey = APIKeyStore.shared.entry(
            for: APIKeyStore.shared.currentSelection(for: .voiceToText)) != nil

        switch recognitionMode {
        case .onDevice:
            // Local was chosen, so speech stays local. No model —
            // say so and download it; the recording never goes to the cloud instead. The default
            // method counts as chosen too: the press downloads, and the wizard's "Model" step
            // tells a newcomer before the first press.
            return localModelRefusal()
        case .cloudBatch, .cloudLive:
            guard hasKey else {
                Log.warn(.voice, "VoiceToText: запись не начата — нет ключа для облачного режима")
                presentMissingKey()
                return .told
            }
            // No network — refuse BEFORE recording. Recording half a minute of speech and
            // reporting the network only at recognition means losing what was said.
            guard !NetworkReachability.shared.isDefinitelyOffline else {
                Log.warn(.voice, "VoiceToText: запись не начата — сети нет")
                return .badge(BadgeText.offline)
            }
            return nil
        }
    }

    /// The local model on a press: record, or start the download and tell — at once, without
    /// waiting for it and without the operation lock, so the hotkey answers within a second and
    /// layout switching and typo fixing keep working during a half-gigabyte download.
    ///
    /// Returns the badge, `.told` when the message already went out as a toast, `nil` to record.
    private func localModelRefusal() -> PressRefusal? {
        let outcome = LocalTranscriber.shared.startDownload(.hotkey)
        // `.retryFromDisk` records: the model is being raised from disk once more, and recognition
        // waits for it.
        if outcome != .proceed && outcome != .retryFromDisk {
            Log.warn(.voice, "VoiceToText: запись не начата — локальная модель: \(outcome)")
        }
        switch LocalModelWording.notice(for: outcome) {
        case .none:
            return nil
        case .badge:
            return BadgeText.localModel(outcome).map { .badge($0) }
        case .infoToast(let line):
            errorToastPresenter?.showVoiceInfoToast(message: line.text, kind: .progress)
            return .told
        case .errorToast(let line):
            errorToastPresenter?.showVoiceErrorToast(message: line.text, actionTitle: "toast.openVoice".loc) { [weak self] in
                self?.onOpenVoiceScreen?()
            }
            return .told
        }
    }

    // MARK: - Path selection

    private var recognitionMode: VoiceRecognitionMode {
        VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
    }

    /// Whether live typing is ACTUALLY possible. The screen doesn't allow an incompatible
    /// combination, but settings may have changed since (key changed, model changed) — then we
    /// honestly fall back to batch mode instead of trying to open a socket that won't open.
    private func shouldUseRealtime() -> Bool {
        guard recognitionMode.isLive else { return false }
        let store = APIKeyStore.shared
        let sel = store.currentSelection(for: .voiceToText)
        guard sel.provider == .openai, store.entry(for: sel) != nil else {
            Log.warn(.voice, "VoiceToText: живая печать выбрана, но ключ не подходит — пакетный режим")
            return false
        }
        // No check of the stored recognition model: it is the FILE model, and the stream goes with
        // its own (`RecognitionModelPlan`). A stored `whisper-1` used to switch live typing off
        // here although it never reached the stream.
        return true
    }

    private func startFileSession() {
        do {
            statusPresenter?.hideMenuBarIcon()
            // Input lost (headset unplugged) → stop and transcribe what was recorded.
            // No point continuing: digital zero is being written to the file while the user
            // sees the timer running and talks into the void.
            recorder.onSignalLost = { [weak self] verdict in
                guard let self, self.recorder.isRecording else { return }
                switch verdict {
                case .ok:
                    return
                case .lost:
                    // There WAS input and it dropped: what was recorded before is worth transcribing.
                    Log.warn(.voice, "VoiceToText: вход пропал — останавливаем запись")
                    self.badgePresenter?.showBadge(BadgeText.inputLost)
                    Task { await self.stopAndTranscribe() }
                case .neverStarted:
                    // There was NO sound at all. Nothing to transcribe here, and it must not be sent
                    // to the cloud: such a "recording" once went to OpenAI and came back as eleven
                    // characters of hallucination, which the product inserted into the user's window.
                    // Paid for with their money and a corrupted text.
                    Log.error(.voice, "VoiceToText: система не дала звук — запись отменена, "
                                      + "в облако НИЧЕГО не отправлено")
                    self.badgePresenter?.showBadge(BadgeText.micNoSignal)
                    self.cancelRecordingSession()
                    // Open settings ONCE per session: otherwise every hotkey press would steal
                    // focus and cover the badge that was just shown.
                    if !self.micSettingsOpened {
                        self.micSettingsOpened = true
                        MicrophonePermission.openMicrophoneSettings()
                    }
                }
            }
            try recorder.start()
            micSettingsOpened = false   // permission granted — show the next denial in settings again
            // Read the setting here too: the batch path showed the badge UNCONDITIONALLY, so
            // "Don't show" didn't work at all, and "At the cursor" behaved like "Top center".
            overlayPresenter?.showVoiceRecordingOverlay(
                elapsedProvider: { [weak self] in self?.elapsedSeconds() ?? 0 },
                onCancel: { [weak self] in self?.cancelRecordingSession() },
                placement: indicatorPlacement
            )
        } catch {
            Log.error(.voice, "VoiceToText: не удалось начать запись: \(error)")
            startDate = nil
            stopTimer()
            finishOverlay()
            statusPresenter?.restoreMenuBarIcon()
            releaseOperation()
            // The refusal must be VISIBLE. It used to go only to the log, and the user got
            // exactly what a successful recording without speech gives — silence.
            switch error {
            case VoiceRecorder.StartFailure.permissionUnknown:
                // Permission not asked yet — show the NATIVE dialog. No badge here on purpose:
                // the system window explains the situation itself, and a badge under it simply
                // wouldn't be read.
                MicrophonePermission.ensurePermission(prompt: true)
            case VoiceRecorder.StartFailure.notPermitted:
                badgePresenter?.showBadge(BadgeText.micDenied)
                // Open settings ONCE per denial session. Otherwise every hotkey press would
                // steal focus into the system window — and also cover the badge that was just
                // shown, so the user wouldn't have time to read it.
                if !micSettingsOpened {
                    micSettingsOpened = true
                    MicrophonePermission.openMicrophoneSettings()
                }
            case VoiceRecorder.StartFailure.deviceUnavailable:
                // A toast, not a badge: a badge has neither room for an explanation nor a
                // click, and the fix isn't in Keyly — the microphone is busy with another
                // app or the wrong input is selected.
                errorToastPresenter?.showVoiceErrorToast(
                    message: "voice.micBusy.body".loc,
                    actionTitle: "voice.micBusy.action".loc,
                    action: { MicrophonePermission.openSoundSettings() }
                )
            default:
                badgePresenter?.showBadge(BadgeText.recordFailed)
            }
        }
    }

    private func startRealtimeSession() {
        let store = APIKeyStore.shared
        let sel = store.currentSelection(for: .voiceToText)
        guard let entry = store.entry(for: sel) else {
            presentMissingKey()
            stopTimer()
            startDate = nil
            releaseOperation()
            return
        }
        // A Claude key saved under OpenAI never goes to the realtime endpoint (see `ensureKeyBelongs`).
        do { try entry.provider.ensureKeyBelongs(entry.value) } catch {
            showRecognitionError(error)
            stopTimer()
            startDate = nil
            releaseOperation()
            return
        }
        // The model that really types while speaking — the same one the screen names and prices
        // (`RecognitionModelPlan`). The stored file model never goes into the stream.
        let model = TranscriptionModelCatalog.plan(for: .cloudLive).inUse

        // If the previous polish is still running, cancel it — otherwise it would overwrite fresh deltas.
        polishTask?.cancel()
        polishTask = nil
        liveLedger = LiveTypingLedger()

        let session = RealtimeVoiceSession()
        session.onFailed = { [weak self] msg in
            guard let self else { return }
            Task { @MainActor in
                await self.handleRealtimeFailure(message: msg)
            }
        }
        // Every delta from the model is typed into the active field right away as a unicode keypress
        // — but only while the keyboard still goes to the field where dictation started
        // (`LiveTypingLedger`: once the cursor leaves, the rest of the speech waits for the clipboard).
        session.onDeltaTyped = { [weak self] delta in
            guard let self else { return }
            // Don't type during finalizing/stop — otherwise a late delta would sneak in after
            // `typed` is captured and desync the field from what we are about to replace.
            // The exception is the wait for the last words: nothing is replaced until it ends.
            guard !self.isTranscribing || self.isCollectingTail else { return }
            let stillHere = self.liveLedger.focusLeft ? false : self.keyboardStillIn(self.focusSnapshot)
            // Secure field: live typing is not allowed. The check is cheap (no BFS/hit test), and
            // focus may have moved to a password field during dictation.
            //
            // Staying silent is not an option: the user keeps talking, text stops appearing
            // mid-sentence, and without an explanation it looks like a breakage. Tell them ONCE per
            // session, otherwise the toast would pop up on every word.
            // The ledger is NOT extended here — otherwise the final replacement would count
            // backspaces for text that isn't in the field and eat someone else's.
            if stillHere, CaretProbe.isSecureNow() {
                if !self.liveTypingBlockedNotified {
                    self.liveTypingBlockedNotified = true
                    Log.warn(.voice, "VoiceToText: живая печать остановлена — защищённое поле")
                    self.badgePresenter?.showBadge(BadgeText.secureTyping)
                }
                return
            }
            switch self.liveLedger.accept(delta, stillInStartField: stillHere) {
            case .skip:
                return
            case .focusJustLeft:
                Log.warn(.voice, "VoiceToText: курсор ушёл из поля — живая печать остановлена, вся диктовка уйдёт в буфер")
                self.badgePresenter?.showBadge(BadgeText.focusLeftTyping)
            case .type(let piece):
                TextInjector.type(piece, source: .combinedSession)
            }
        }
        liveTypingBlockedNotified = false   // new session — warn again
        realtimeSession = session

        // No text overlay — the text goes straight into the field with the cursor. But a compact
        // "recording" indicator is shown — where the person put it: the placement used to reach
        // only the batch plate, and the live indicator always sat at top center.
        statusPresenter?.hideMenuBarIcon()
        realtimeIndicatorPresenter?.showRealtimeIndicator(
            session: session,
            elapsedProvider: { [weak self] in self?.elapsedSeconds() ?? 0 },
            placement: indicatorPlacement
        )
        // Language from settings. "Auto" = no code at all (`nil`): a forced language on mixed
        // ru/en speech hurts more than it helps. "Auto" used to send "ru" here.
        session.start(apiKey: entry.value, model: model, language: VoiceLanguage.stored.apiCode)
    }

    /// Auto-fallback: realtime failed — try sending the accumulated audio through the regular
    /// /v1/audio/transcriptions so the user gets at least something.
    private func handleRealtimeFailure(message: String) async {
        guard let session = realtimeSession else { return }
        session.onDeltaTyped = nil
        // Ahead is an attempt to transcribe the accumulated audio via the file path — that is
        // processing, and it must be visible. The badge is hidden in `defer`, not here.
        realtimeIndicatorPresenter?.markRealtimeIndicatorProcessing()
        defer { finishOverlay(); statusPresenter?.restoreMenuBarIcon(); releaseOperation() }
        // At least 1.5 s — on short recordings whisper models sometimes return an echo
        // of the prompt instead of "empty". 1.5 s guarantees the file contains speech.
        let hasUsableAudio = session.capturedSeconds >= 1.5
        let ledger = liveLedger
        let typed = ledger.typed
        let field = focusSnapshot
        Log.error(.voice, "VoiceToText: realtime failed (\(message)), captured=\(String(format: "%.2f", session.capturedSeconds))s, typed=\(typed.count) chars")

        stopTimer()
        startDate = nil
        realtimeSession = nil
        statusAnimator?.endMenuAnimation()

        guard hasUsableAudio else {
            // There was no connection — roll back what was typed (if anything got through).
            if !typed.isEmpty {
                _ = await editStartFieldIfSafe(ledger, field: field, oldLength: typed.count, newText: "")
            }
            if !MicrophonePermission.isAuthorized {
                // No sound because macOS keeps the microphone closed: "the internet or the key"
                // would send the person to the wrong place — the fix is the system's Privacy pane.
                errorToastPresenter?.showVoiceErrorToast(message: "module.tryOut.voice.noMic".loc,
                                                         fix: .microphoneAccess)
            } else {
                errorToastPresenter?.showVoiceErrorToast(
                    message: "voice.err.realtimeFailed".loc
                )
            }
            liveLedger = LiveTypingLedger()
            focusSnapshot = nil
            return
        }

        await insertWholeRecording(of: session, ledger: ledger, field: field,
                                   writeFailedMessage: message, afterLiveFailure: true)
    }

    /// Recognizes the whole recording through the file path and puts the text into the start field
    /// instead of what live typing left there. Shared by a broken live channel and by a stop before
    /// the first words. The caller owns the indicator and the operation lock.
    private func insertWholeRecording(of session: RealtimeVoiceSession, ledger: LiveTypingLedger,
                                      field: FocusSnapshot?, writeFailedMessage: String,
                                      afterLiveFailure: Bool) async {
        let typed = ledger.typed
        // Dump the PCM to a WAV file and send it the regular way.
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("realtime-fallback-\(UUID().uuidString).wav")
        guard session.writeCapturedAudio(to: tempURL) else {
            errorToastPresenter?.showVoiceErrorToast(message: writeFailedMessage)
            focusSnapshot = nil
            return
        }

        Log.warn(.voice, "VoiceToText: fallback start, wav=\(tempURL.lastPathComponent)")
        // The transport stays out of sight, but the failure does not: once the text is in the
        // field, a toast says live typing didn't work (`announceLiveFallback`).
        transcribingHolders += 1
        defer {
            transcribingHolders -= 1
            try? FileManager.default.removeItem(at: tempURL)
        }

        statusAnimator?.beginMenuAnimation()
        defer { statusAnimator?.endMenuAnimation() }

        do {
            let raw = try await transcriptionService.transcribe(url: tempURL)
            Log.warn(.voice, "VoiceToText: fallback вернул текст длиной \(raw.count)")
            // Esc during the fallback = the dictation is cancelled, same as Esc during live typing:
            // what got typed is rolled back and nothing new is inserted.
            if await rollBackFallbackIfCancelled(ledger, field: field) { return }

            // Paragraph formatting in the fallback goes through the LLM (as in the file-based path).
            let formatted = await TextPolisher.apply(raw, target: .forVoice())
            // The polish takes seconds — Esc may have come during it, and the badge already says "Cancelled".
            if await rollBackFallbackIfCancelled(ledger, field: field) { return }
            let trimmed = formatted.trimmingCharacters(in: .whitespacesAndNewlines)

            // Replace what realtime typed with the final fallback text — or, if the cursor has left
            // the start field, leave the field alone and hand the text over via the clipboard.
            if !trimmed.isEmpty {
                if CaretProbe.isSecureNow() {
                    // The same refusal as live typing: nothing is typed into a password field.
                    badgePresenter?.showBadge(BadgeText.secureTyping)
                } else if await editStartFieldIfSafe(ledger, field: field, oldLength: typed.count, newText: trimmed) {
                    if afterLiveFailure { announceLiveFallback() }
                } else {
                    bufferBecauseFocusLeft(trimmed)
                }
            } else if !typed.isEmpty {
                _ = await editStartFieldIfSafe(ledger, field: field, oldLength: typed.count, newText: "")
            } else if !afterLiveFailure {
                badgePresenter?.showBadge(BadgeText.nothingHeard)
            }
            liveLedger = LiveTypingLedger()
            focusSnapshot = nil
        } catch {
            Log.error(.voice, "VoiceToText: fallback transcribe failed: \(error.localizedDescription)")
            if !typed.isEmpty {
                _ = await editStartFieldIfSafe(ledger, field: field, oldLength: typed.count, newText: "")
            }
            liveLedger = LiveTypingLedger()
            if !OperationGate.cancelledNow() { showRecognitionError(error) }
            focusSnapshot = nil
        }
    }

    /// Live typing failed and the whole text was inserted at once. Said only when the text really
    /// landed in the field: when it went to the clipboard, the clipboard badge speaks, and "inserted"
    /// would be untrue.
    private func announceLiveFallback() {
        guard !liveFallbackAnnounced else {
            Log.warn(.voice, "VoiceToText: печать на лету снова не сработала — вставлено целиком (тост в этом сеансе уже был)")
            return
        }
        liveFallbackAnnounced = true
        Log.warn(.voice, "VoiceToText: печать на лету не сработала — вставлено целиком, показан тост")
        errorToastPresenter?.showVoiceInfoToast(message: "toast.voice.liveFellBack".loc, kind: .warning)
    }

    /// `true` = Esc cancelled the dictation: the live-typed text is rolled back and the fallback stops.
    private func rollBackFallbackIfCancelled(_ ledger: LiveTypingLedger, field: FocusSnapshot?) async -> Bool {
        guard OperationGate.cancelledNow() else { return false }
        Log.warn(.voice, "VoiceToText: fallback отменён по Esc — откатываем набранное")
        if !ledger.typed.isEmpty {
            _ = await editStartFieldIfSafe(ledger, field: field, oldLength: ledger.typed.count, newText: "")
        }
        liveLedger = LiveTypingLedger()
        focusSnapshot = nil
        return true
    }

    /// Edits the start field only while it is safe: the ledger allows it (the cursor never left during
    /// dictation) and the keyboard still goes there NOW — post-processing and the fallback take seconds,
    /// and the person may switch away meanwhile. Otherwise the backspaces erase someone else's text.
    /// `false` = the field was not touched.
    private func editStartFieldIfSafe(_ ledger: LiveTypingLedger, field: FocusSnapshot?,
                                      oldLength: Int, newText: String) async -> Bool {
        guard ledger.mayEditField, keyboardStillIn(field) else {
            Log.warn(.voice, "VoiceToText: курсор не в исходном поле — поле не трогаем")
            return false
        }
        await replaceTypedText(oldLength: oldLength, newText: newText)
        return true
    }

    /// The cursor left the start field: the dictation goes to the clipboard, and the badge says so —
    /// otherwise the person looks for the text on screen and decides voice didn't work.
    private func bufferBecauseFocusLeft(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        ClipboardManager.write(trimmed)
        badgePresenter?.showBadge(BadgeText.focusLeftBuffered)
    }

    /// The cursor left during live dictation: the WHOLE dictation (typed + said afterwards) goes to the
    /// clipboard, processed by the chosen level if it needs a model. What got into the start field stays.
    private func bufferAfterFocusLeft(_ text: String, target: TextPolishTarget, level: TextPolishLevel) {
        guard level.requiresLLM, target.isUsable else {
            bufferBecauseFocusLeft(text)
            finishOverlay()
            statusPresenter?.restoreMenuBarIcon()
            releaseOperation()
            return
        }
        polishTask?.cancel()
        operationToken?.cancelBadge = BadgeText.polishCancelled
        polishTask = Task { @MainActor [weak self] in
            defer {
                self?.finishOverlay()
                self?.statusPresenter?.restoreMenuBarIcon()
                self?.polishTask = nil
                self?.releaseOperation()
            }
            let processed = await TextPolisher.apply(text, level: level, target: target)
            // Esc drops only the rewrite: the dictation itself is still the person's only result.
            let cancelled = Task.isCancelled || OperationGate.cancelledNow()
            self?.bufferBecauseFocusLeft(cancelled ? text : processed)
        }
    }

    /// The SAME reading of a recognition error as the file path's toasts and the try-out
    /// (`TranscriptionService.userMessage`). A second, shorter copy lived here and said "Speech was
    /// not recognized" for a dead key or an empty balance.
    private func humanReadableError(_ error: Error) -> String {
        TranscriptionService.userMessage(
            for: error, provider: APIKeyStore.shared.currentSelection(for: .voiceToText).provider)
    }

    private func presentMissingKey() {
        missingKeyPresenter?.presentMissingKey(for: .voiceToText, feature: "module.voiceToText.title".loc)
    }

    /// A recognition failure, with the click leading where its cause is fixed (`RecognitionFixRoute`):
    /// the key rows of the voice screen, the top of that screen for the model, or nowhere for the
    /// network and the service.
    private func showRecognitionError(_ error: Error) {
        let message = humanReadableError(error)
        switch RecognitionFixRoute.place(for: error) {
        case .keys:
            errorToastPresenter?.showVoiceErrorToast(message: message, fix: .feature(.voiceToText))
        case .model:
            errorToastPresenter?.showVoiceErrorToast(message: message, actionTitle: "toast.openVoice".loc) { [weak self] in
                self?.onOpenVoiceScreen?()
            }
        case .nowhere:
            errorToastPresenter?.showVoiceErrorToast(message: message, fix: .nowhere)
        }
    }

    // MARK: - Recording lifecycle

    // MARK: - Recording lifecycle

    private func stopAndTranscribe() async {
        guard !isTranscribing else { return }
        transcribingHolders += 1
        defer { transcribingHolders -= 1 }
        // Cleanup via defer — otherwise an early return (no audio file) would leave the menu bar
        // icon hidden forever and wouldn't reset focusSnapshot for the next session.
        defer {
            recorder.deleteFile()
            focusSnapshot = nil
            statusPresenter?.restoreMenuBarIcon()
            finishOverlay()
            releaseOperation()
        }

        recorder.stop()
        stopTimer()
        startDate = nil
        // The badge STAYS until recognition finishes and changes its look. It is the only sign
        // that the recording was accepted and is being processed: it used to disappear here, and
        // a user who didn't see text within a second pressed the hotkey a second time.
        overlayPresenter?.markVoiceOverlayProcessing()

        let url = recorder.tempAudioURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            Log.warn(.voice, "VoiceToText: нет аудиофайла — запись не состоялась")
            badgePresenter?.showBadge(BadgeText.recordFailed)
            return
        }

        do {
            statusAnimator?.beginMenuAnimation()
            defer { statusAnimator?.endMenuAnimation() }
            // Engine choice from settings. The local path has no silent cloud fallback: inserting
            // nothing silently is worse than refusing with a reason (see below).
            let mode = recognitionMode
            let text: String
            // Take the local path when the model is ready OR its files are on disk.
            //
            // This used to check only `state.isReady`, which means "loaded into RAM" — a state that
            // resets on every app launch. A downloaded model was loaded into memory only by the
            // "Download" button on the settings screen, so after a restart the product declared it
            // missing. The reason for the original condition ("`transcribe` must not download a
            // gigabyte during dictation") still holds and is covered by the file check: the set is
            // on disk — so `prepare()` only loads it into memory in seconds, downloading nothing.
            if mode == .onDevice, LocalTranscriber.shared.isUsable,
               let local = await LocalTranscriber.shared.transcribe(url: url) {
                text = local.text
                Log.info(.voice, "VoiceToText: распознано локально, ×\(String(format: "%.1f", local.realtimeFactor)) от реального времени")
            } else if mode == .onDevice {
                // The selected mode is NOT silently replaced with another — especially when the
                // replacement changes the DATA ROUTE. This used to say "go to the cloud": the user
                // chose "On this computer" so their speech wouldn't leave the machine, the screen
                // promised "works without network or key", and the recording went to OpenAI with
                // their own key. The only trace was a log line — and a log is not consent.
                // There is no exception any more: the old remembered "cloud" answer is erased at
                // launch (`LegacyCloudAnswerMigration`).
                //
                // "Downloaded" and "worked" are DIFFERENT things, and the message must tell them
                // apart: a user with a downloaded model must not be offered to download it again.
                if LocalTranscriber.isDownloadedOnDisk {
                    Log.warn(.voice, "VoiceToText: локальная модель не дала результата (файлы на месте) — ОТКАЗ, в облако не уходим")
                    badgePresenter?.showBadge(BadgeText.localModelFailed)
                } else {
                    // The files went away during the recording: the same answer as a press —
                    // say so and download.
                    Log.warn(.voice, "VoiceToText: локальной модели нет (файлы пропали) — ОТКАЗ, в облако не уходим")
                    // `nil` here = the model is still in memory and yet gave nothing: say "failed",
                    // never stay silent.
                    let refusal = localModelRefusal() ?? .badge(BadgeText.localModelFailed)
                    if case .badge(let message) = refusal { badgePresenter?.showBadge(message) }
                }
                return
            } else {
                text = try await transcriptionService.transcribe(url: url)
            }
            Log.info(.voice, "VoiceToText: транскрипция получена, \(text.count) симв.")  // the text itself is NOT logged (privacy)
            // Esc while "Processing…" is a real cancel: the badge says "Cancelled", so nothing may be
            // inserted afterwards. Checked BEFORE the polish too — no paid LLM call for text that is
            // thrown away.
            if OperationGate.cancelledNow() {
                Log.warn(.voice, "VoiceToText: отменено по Esc во время распознавания — текст не вставляем")
                return
            }
            // The post-processing tail shared by ALL recognition methods. It used to hang only on
            // the OpenAI branch of the file path: Gemini and the local model returned raw text, and
            // the enabled "paragraphs" and "anglicisms" settings simply had no effect on them.
            let polished = await TextPolisher.apply(text, target: .forVoice())
            #if DEBUG
            // Local model vs cloud measurement. Started BEFORE insertion, but runs asynchronously
            // and doesn't delay it — otherwise the measurement would distort the impression of
            // speed, which is the very reason the local model is being considered.
            ASRCompare.compare(cloudText: text, audioURL: url)
            #endif

            // An empty result is neither success nor failure but "didn't catch that". An empty
            // string used to go silently into the paste: the user saw nothing at all and couldn't
            // tell whether the app broke or they spoke too quietly.
            guard !polished.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                Log.warn(.voice, "VoiceToText: распознавание вернуло пустой текст")
                badgePresenter?.showBadge(BadgeText.nothingHeard)
                return
            }

            await restoreFocusIfPossible()
            // Add a space before insertion if the caret sits right after a letter or a period
            // ("…or not.This is a penalty" — dictated text stuck to the previous sentence, and
            // the user had to fix it by hand).
            let toInsert = InsertSpacing.prepared(polished, previous: characterBeforeCaret())
            // The polish and focus restore above take seconds — Esc may have come during them.
            if OperationGate.cancelledNow() {
                Log.warn(.voice, "VoiceToText: отменено по Esc перед вставкой — текст не вставляем")
                return
            }
            pendingInsertText = toInsert
            guard canInsertRecognizedText() else { return }
            let keepInClipboard = UserDefaults.standard.object(forKey: SettingsKeys.voiceKeepInClipboard) as? Bool ?? true
            await TextInjector.paste(toInsert, source: .combinedSession, style: .physicalCommandKey,
                                     clipboard: keepInClipboard ? .keepResult : .restoring,
                                     context: "voice:transcribe")
            if keepInClipboard, overlayPresenter?.markVoiceOverlayCopied() == true {
                overlayHidesItself = true
            }
            // Count WORDS, and only those actually inserted: when the gate above refuses
            // we never get here, and dictation into the clipboard doesn't increase the counter.
            UsageStatsStore.shared.record(.dictatedWords, count: polished.wordCount)
        } catch {
            if let apiErr = error as? APIKeyError, apiErr == .missingKey {
                presentMissingKey()
            } else if !(error is CancellationError), !OperationGate.cancelledNow() {
                // The service toasts each failed attempt with its text only, and that click led to
                // the voice screen whatever the cause. The last one is shown again — the same text,
                // now with the click going where this cause is fixed.
                showRecognitionError(error)
            }
            Log.error(.voice, "VoiceToText: все попытки исчерпаны: \(error)")
        }
    }

    /// The character left of the caret — needed to decide whether to put a space before the insertion.
    ///
    /// Read via Accessibility and ONLY one character: fetching the whole field value for one
    /// character means pulling someone else's document into memory. If it can't be read, assume
    /// the caret is at the start: an extra space is more noticeable and worse than a missing one.
    private func characterBeforeCaret() -> Character? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeBitCast(focused, to: AXUIElement.self)

        var rangeRaw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRaw) == .success,
              let rangeRaw, CFGetTypeID(rangeRaw) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(unsafeDowncast(rangeRaw, to: AXValue.self), .cfRange, &range),
              range.location > 0 else { return nil }

        var previous = CFRange(location: range.location - 1, length: 1)
        guard let previousValue = AXValueCreate(.cfRange, &previous) else { return nil }
        var textRaw: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
                element, kAXStringForRangeParameterizedAttribute as CFString,
                previousValue, &textRaw) == .success,
              let text = textRaw as? String else { return nil }
        return text.first
    }

    private func cancelRecordingSession() {
        if realtimeSession != nil {
            cancelRealtimeSession()
            return
        }
        // Live typing is over and the background polish is still running: the typed text STAYS in
        // the field as spoken, only the rewrite is dropped (the badge says so — `cancelBadge`).
        // The task's own `defer` releases the lock and hides the overlay.
        if let task = polishTask {
            task.cancel()
            Log.warn(.voice, "VoiceToText: обработка живой печати отменена по Esc — текст оставлен как есть")
            return
        }
        guard recorder.isRecording else { return }
        statusAnimator?.endMenuAnimation()
        recorder.stop()
        stopTimer()
        finishOverlay()
        startDate = nil
        recorder.deleteFile()
        focusSnapshot = nil
        statusPresenter?.restoreMenuBarIcon()
        releaseOperation()
        Log.warn(.voice, "VoiceToText: запись отменена")
    }

    private func cancelRealtimeSession() {
        guard let session = realtimeSession else { return }
        session.onDeltaTyped = nil
        finishOverlay()
        let ledger = liveLedger
        let field = focusSnapshot
        polishTask?.cancel()
        polishTask = nil
        session.cancel()
        realtimeSession = nil
        statusAnimator?.endMenuAnimation()
        stopTimer()
        startDate = nil
        focusSnapshot = nil
        // Roll back what was typed so far — only in the start field, never in whatever has focus now.
        if !ledger.typed.isEmpty {
            Task { @MainActor in
                _ = await self.editStartFieldIfSafe(ledger, field: field, oldLength: ledger.typed.count, newText: "")
            }
        }
        liveLedger = LiveTypingLedger()
        statusPresenter?.restoreMenuBarIcon()
        releaseOperation()
        Log.warn(.voice, "VoiceToText: realtime отменено")
    }

    private func stopRealtimeAndPaste() async {
        guard let session = realtimeSession else { return }
        if isTranscribing { return }
        transcribingHolders += 1
        defer { transcribingHolders -= 1 }

        // Do NOT hide the indicator: the last words and post-processing are ahead and will still
        // edit the field. It used to be removed here — and all that time the user saw nothing,
        // although the text under the cursor could change at any moment.
        realtimeIndicatorPresenter?.markRealtimeIndicatorProcessing()
        stopTimer()
        startDate = nil

        // The words run behind the speech: keep typing them for a moment after the stop. They are
        // appended to what is already in the field, exactly as while speaking.
        isCollectingTail = true
        defer { isCollectingTail = false }
        try? await Task.sleep(nanoseconds: UInt64(Self.lastPieceSeconds * 1_000_000_000))
        // Esc or a broken channel took the dictation over during the wait (here and below).
        guard realtimeSession === session else { return }
        // No words at all — the whole recording is recognized instead (or nothing, if nobody spoke).
        let recovery = LiveStopRecovery.decide(heardWords: session.heardWords, pcm: session.capturedPCM)
        if recovery == .keepTyped {
            let outcome = await session.finishTail(limit: Self.tailLimit)
            Log.info(.voice, "VoiceToText: конец фразы — \(outcome)")
            if case .failed(let message) = outcome {
                await handleRealtimeFailure(message: message)
                return
            }
            guard realtimeSession === session else { return }
        }

        // CRITICAL: detach live typing BEFORE reading the ledger. Otherwise deltas already received
        // from the server and still queued on the main actor would fire AFTERWARDS — typing more
        // text into the field while we count backspaces from the already captured `typed`. The
        // field and `typed` would desync → cursor in the middle, garbage letters.
        isCollectingTail = false
        session.onDeltaTyped = nil
        // The text is already in the field thanks to live delta typing.
        let ledger = liveLedger
        let typed = ledger.typed
        let field = focusSnapshot
        session.cancel()
        realtimeSession = nil

        if recovery == .recognizeWhole {
            Log.info(.voice, "VoiceToText: остановлено до первых слов — распознаём запись целиком")
            statusAnimator?.endMenuAnimation()
            await insertWholeRecording(of: session, ledger: ledger, field: field,
                                       writeFailedMessage: "voice.err.generic".loc, afterLiveFailure: false)
            finishOverlay()
            statusPresenter?.restoreMenuBarIcon()
            releaseOperation()
            return
        }
        if recovery == .nothingHeard {
            Log.info(.voice, "VoiceToText: остановлено до первых слов, речи в записи нет")
            badgePresenter?.showBadge(BadgeText.nothingHeard)
        }

        liveLedger = LiveTypingLedger()
        focusSnapshot = nil

        // Background post-processing — the same level and the same code as the file path
        // (`TextPolisher`). There used to be a separate pair of conditions with its own priority:
        // with polishing on, paragraph splitting was silently ignored.
        let level = TextPolisher.level
        let target = TextPolishTarget.forVoice()
        if !ledger.mayEditField {
            bufferAfterFocusLeft(ledger.fullText, target: target, level: level)
            return
        }
        if !typed.isEmpty, level.requiresLLM, target.isUsable {
            startBackgroundPostProcess(typed: typed, field: field, target: target, level: level)
        } else {
            // Nothing to process — dictation ends right here, remove the badge.
            finishOverlay()
            statusPresenter?.restoreMenuBarIcon()
            releaseOperation()
        }
    }

    /// Recording badge placement — THE key the UI writes.
    ///
    /// This used to read the legacy key `voiceIndicatorEnabled`, which had NOT A SINGLE writer:
    /// it always returned the default `true`. The picker on the voice screen wrote
    /// `voiceIndicatorPlacement`, and nobody read that key. The control toggled, was saved and
    /// affected nothing — a phantom setting, including the "Don't show" option, which showed.
    private var indicatorPlacement: VoiceIndicatorPlacement {
        VoiceIndicatorPlacement(
            rawValue: UserDefaults.standard.string(forKey: SettingsKeys.voiceIndicatorPlacement) ?? ""
        ) ?? .default
    }

    /// Starts post-processing in the background. The menu bar icon stays hidden until
    /// the pass finishes. If the result differs, the tail after the common prefix is
    /// replaced via a lossless AX substitution.
    private func startBackgroundPostProcess(typed: String, field: FocusSnapshot?,
                                            target: TextPolishTarget, level: TextPolishLevel) {
        polishTask?.cancel()
        // Esc from here on cancels only the rewrite — the plain "Cancelled" would suggest the text is gone.
        operationToken?.cancelBadge = BadgeText.polishCancelled
        polishTask = Task { @MainActor [weak self] in
            defer {
                // The "Processing…" badge was kept exactly until this point: post-processing edits
                // already inserted text, and removing the sign of work earlier would promise
                // that the field won't be touched anymore.
                self?.finishOverlay()
                self?.statusPresenter?.restoreMenuBarIcon()
                self?.polishTask = nil
                // Release the lock HERE, not in stopRealtimeAndPaste: post-processing runs
                // in the background and keeps editing the field after stop returns.
                self?.releaseOperation()
            }
            let processed = await TextPolisher.apply(typed, level: level, target: target)
            if Task.isCancelled || OperationGate.cancelledNow() { return }
            let trimmed = processed.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == typed { return }
            guard let self else { return }
            let common = typed.commonPrefix(with: trimmed)
            let toDelete = typed.count - common.count
            let toType = String(trimmed.dropFirst(common.count))

            // Diagnostics: compare what WE think we typed (typed) with what is ACTUALLY
            // in the field now (via AX kAXValue). If lengths/suffix differ — backspaces
            // were counted from the wrong length, and the cursor will end up in the middle.
            let fieldText = self.axFocusedFieldValue()
            let fieldLen = fieldText?.count ?? -1
            let endsWithTyped = fieldText?.hasSuffix(typed) ?? false
            Log.info(.voice, "VoiceToText: post-process(\(level.rawValue)) typed=\(typed.count) field=\(fieldLen) endsWithTyped=\(endsWithTyped) toDelete=\(toDelete) toType=\(toType.count)")

            // The processing took seconds — the person may have switched away. Then the raw text stays
            // in the start field and the processed one goes to the clipboard: backspaces now would land
            // in someone else's field.
            guard self.keyboardStillIn(field) else {
                Log.warn(.voice, "VoiceToText: курсор ушёл за время обработки — обработанный текст в буфер")
                self.bufferBecauseFocusLeft(trimmed)
                return
            }
            await self.replaceTypedText(oldLength: toDelete, newText: toType)
        }
    }



    /// Replaces the last oldLength characters with newText:
    /// a burst of backspaces (erasing the flat live input from the cursor) → PASTING the new
    /// text via the clipboard (Cmd+V), not unicode typing.
    ///
    /// Why paste and not keystroke typing: the final text contains `\n\n` (paragraphs).
    /// A synthetic newline press in a regular editor is a line break, but in terminal fields
    /// (Claude Code, etc.) newline means "send", so keystroke retyping there broke off at the
    /// first `\n`, the counters desynced and the cursor ended up in the middle. A paste goes
    /// through bracketed paste — terminals insert line breaks literally without executing them.
    /// Backspace over the flat live input (no `\n`) is safe everywhere.
    private func replaceTypedText(oldLength: Int, newText: String) async {
        if oldLength > 0 {
            await TextInjector.deleteBackward(oldLength, source: .combinedSession)
            // Wait until the app applies all deletions before inserting the new text —
            // events go through one FIFO queue, but leave a margin for slow apps.
            try? await Task.sleep(nanoseconds: 60_000_000)  // 60 ms
        }
        guard !newText.isEmpty else { return }
        // Without line breaks, type with keys — the clipboard isn't touched at all.
        // With line breaks (paragraphs) a paste is needed: in terminal fields a newline press
        // means "send", while bracketed paste inserts line breaks literally.
        if newText.contains("\n") {
            await TextInjector.paste(newText, source: .combinedSession, style: .physicalCommandKey, context: "voice:replace")
        } else {
            TextInjector.type(newText, source: .combinedSession)
        }
    }



    /// Reads the active field's text via AX (kAXValue). For desync diagnostics.
    private func axFocusedFieldValue() -> String? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeBitCast(focused, to: AXUIElement.self)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
        return value as? String
    }


    // MARK: - Timer

    private func startTimer() {
        updateTimerLabel()
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateTimerLabel()
        }
        if let t = recordingTimer { RunLoop.main.add(t, forMode: .common) }
    }

    /// Stops the TIMER, but not the badge.
    ///
    /// This method used to remove the badge too — so it disappeared exactly when the user
    /// released the hotkey: recognition followed, nothing happened on screen, and that was
    /// indistinguishable from "didn't work". The badge is now removed at every point where
    /// dictation FINISHES (`finishOverlay`), not when the timer stops.
    private func stopTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        statusPresenter?.hideVoiceTimer()
    }

    /// Dictation is completely over (text inserted, refusal shown, cancelled) — remove both
    /// badges. Both, because the recognition path may have changed along the way (fallback).
    private func finishOverlay() {
        // After "copied" the plate stays a moment and hides itself.
        if overlayHidesItself {
            overlayHidesItself = false
        } else {
            overlayPresenter?.hideVoiceRecordingOverlay()
        }
        realtimeIndicatorPresenter?.hideRealtimeIndicator()
    }

    private var overlayHidesItself = false

    private func updateTimerLabel() {
        guard let start = startDate else { return }
        let elapsed = Int(Date().timeIntervalSince(start))
        statusPresenter?.showVoiceTimer(String(format: "🎙 %d:%02d", elapsed / 60, elapsed % 60))
    }

    private func elapsedSeconds() -> Int {
        guard let startDate else { return 0 }
        return Int(Date().timeIntervalSince(startDate))
    }

    // MARK: - Focus

    /// System-wide focus first, then the frontmost app's own (`AXRead.keyboardFocus`) — the same way
    /// `keyboardStillIn` asks later, so the two elements are comparable. The system-wide query alone
    /// fails with "cannot complete" in some apps (seen in a Safari web app: -25204, while
    /// the app's own focus answered): the snapshot came out empty, and live typing silently lost its
    /// "cursor left the field" guard and the file path its focus restore.
    private func captureFocusSnapshot() -> FocusSnapshot? {
        guard AXIsProcessTrusted() else { return nil }
        let app = NSWorkspace.shared.frontmostApplication
        guard let focus = AXRead.keyboardFocus(frontmostPID: app?.processIdentifier) else { return nil }
        return FocusSnapshot(app: app, element: focus.element)
    }

    /// Whether keystrokes still go to the field where dictation started. Unknown (no start snapshot, or
    /// accessibility didn't answer) counts as "still there" — the behavior before this check — rather
    /// than stopping typing for no visible reason.
    private func keyboardStillIn(_ field: FocusSnapshot?) -> Bool {
        guard let field else { return true }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard let now = AXRead.keyboardFocus(frontmostPID: front) else { return true }
        return CFEqual(now.element, field.element)
    }

    // MARK: - Gate for inserting recognized text

    /// Whether recognized text may be inserted into the current focus.
    ///
    /// Voice was the ONLY service without caret probes: it inserted both where there is no input
    /// field at all (desktop, Finder — the paste went nowhere, while the result counted as
    /// delivered) and into password fields (the model's output overwrote the password being typed).
    ///
    /// Call AFTER `restoreFocusIfPossible()` — before focus is restored our own app is in front,
    /// and the probe would describe it instead of the target.
    ///
    /// `false` → the text stays on the clipboard (the caller puts it there) + a toast: silently
    /// losing the dictation is not allowed, it is the only result of the user's work.
    private func canInsertRecognizedText() -> Bool {
        // Tier gate: always insert, except for an unambiguous "this is not a text field".
        // In Electron/web the caret tier is almost unreachable, so ambiguous/editable — insert.
        let caret = CaretProbe.resolve(context: "voice:insert")
        if caret.isDefinitelyNotField {
            // SILENTLY to the clipboard, by design: if we couldn't tell where to insert the text,
            // it has landed on the clipboard, which is fine. A message about a normal outcome
            // only gets in the way.
            Log.warn(.voice, "VoiceToText: нет поля ввода (.none) — текст в буфере, молча")
            ClipboardManager.write(pendingInsertText)
            return false
        }
        // Secure is checked LAST: resolve() above spends up to 0.28 s walking the tree, and in
        // that time focus may have moved to a password field. The check must sit right before insertion.
        if CaretProbe.isSecureNow() {
            Log.warn(.voice, "VoiceToText: secure-поле — вставка отменена, текст в буфере")
            return refuseInsertion(reason: BadgeText.secureBuffered, caretRect: caret.caretRect)
        }
        return true
    }

    /// Refusing to insert: the dictation is NOT lost — it goes to the clipboard and we say why.
    /// The channel is the badge at the caret, not an error toast: this is a normal refusal, not
    /// a failure, and an error toast offers to open settings that have nothing to do with it.
    private func refuseInsertion(reason: BadgeMessage, caretRect: CGRect?) -> Bool {
        ClipboardManager.write(pendingInsertText)
        badgePresenter?.showBadge(reason, caretRect: caretRect)
        return false
    }

    /// The text being inserted right now: the gate needs it to put it on the clipboard on refusal.
    private var pendingInsertText: String = ""

    /// Whether the user was told in THIS session that live typing stopped (the toast is shown once).
    private var liveTypingBlockedNotified = false

    /// Whether the Privacy settings were already opened because of a microphone denial. Reset as soon
    /// as recording actually starts — i.e. permission was granted, and the next denial deserves the window again.
    private var micSettingsOpened = false

    /// Operation lock for the whole dictation. Kept in a property, not in `defer`: dictation starts
    /// in one call (hotkey) and ends in another (second hotkey press, cancel, realtime failure).
    private var operationToken: OperationGate.Token?

    /// Releases the lock. Call at EVERY point where dictation finishes — otherwise the next hotkey
    /// press gets "Already working…" and voice stays dead until restart.
    private func releaseOperation() {
        // Dictation is over — give the meter back to the screen if that section is still open.
        InputLevelMonitor.shared.resumeAfterDictation()
        operationToken?.release()
        operationToken = nil
    }

    private func restoreFocusIfPossible() async {
        guard let snapshot = focusSnapshot else { return }
        snapshot.app?.activate()
        try? await Task.sleep(nanoseconds: 140_000_000)
        AXUIElementSetAttributeValue(snapshot.element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    }

}
