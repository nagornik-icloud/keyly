import AppKit
import Combine
import Foundation

/// Keeps the selected recognition method WORKING, and says so when it changes it.
///
/// One observer instead of checks scattered over the screen and the dictation path: availability
/// changes in three places (keys, the selected recognition key, the local model state), and a
/// check living in one of them misses the others. The decision itself is
/// `VoiceModeFallback`; this class only gathers its inputs, writes the result and tells the person.
///
/// Silent in service runs (demo, QA, probes): their keys are not the person's, and a switch there
/// would rewrite a real setting because of a fake key list.
@MainActor
final class VoiceModeReconciler: ObservableObject {

    static let shared = VoiceModeReconciler()

    /// The last automatic switch. The voice screen explains it until the person picks a method.
    @Published private(set) var note: VoiceModeSwitchNote?

    /// Who shows the toast when the switch happened away from the voice screen.
    weak var toastPresenter: VoiceErrorToastPresenting?

    private let defaults = UserDefaults.standard
    private var subscriptions = Set<AnyCancellable>()
    private var started = false
    /// The voice screen is on display: a switch made there is already visible as the line in the
    /// "Recognition method" block, and a toast on top of it would repeat it.
    private var visibleVoiceScreens = 0

    private init() {
        note = Self.loadNote(from: defaults)
    }

    // MARK: - Triggers

    /// At launch: subscribes to everything availability depends on and checks once right away —
    /// a key may have disappeared while the app wasn't running.
    func start() {
        guard !started else { return }
        started = true
        guard !AppRunMode.isToolRun else { return }
        // "Back to X" is news for one session; after a restart it explains nothing.
        if note?.kind == .restored { saveNote(nil) }

        let store = APIKeyStore.shared
        Publishers.Merge4(
            store.$keys.map { _ in () },
            store.$selectedVoiceToText.map { _ in () },
            LocalTranscriber.shared.$state.map { _ in () },
            // The method itself lives in settings. Also catches a settings import writing the
            // method — that is the person's new choice.
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in () }
        )
        // `@Published` fires BEFORE the new value is stored, and our own settings write must not
        // re-enter `reconcile` from inside itself: decide on a later main-loop turn, one decision
        // per burst of changes.
        .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
        .sink { [weak self] _ in MainActor.assumeIsolated { self?.reconcile() } }
        .store(in: &subscriptions)

        reconcile()
    }

    /// Bring the method in line with what works. Also called right before dictation starts:
    /// the debounced subscription may not have fired yet, and the refusal check reads the method.
    func reconcile() {
        guard !AppRunMode.isToolRun else { return }
        let current = currentMode
        let storedChosen = VoiceRecognitionMode(
            rawValue: defaults.string(forKey: SettingsKeys.voiceChosenRecognitionMode) ?? "")
        let chosen = VoiceModeFallback.chosen(stored: storedChosen, current: current,
                                              lastSwitchTarget: note?.kind == .switched ? note?.to : nil)
        if storedChosen != chosen {
            defaults.set(chosen.rawValue, forKey: SettingsKeys.voiceChosenRecognitionMode)
        }
        // A note about a method that is no longer selected is stale: someone else changed it.
        if let note, note.to != current { saveNote(nil) }

        switch VoiceModeFallback.decide(current: current, chosen: chosen, availability: availability()) {
        case .keep, .stuck:
            return
        case .switchTo(let target, let reason):
            apply(VoiceModeSwitchNote(kind: .switched, from: current, to: target, reason: reason, date: Date()))
        case .restore(let target):
            apply(VoiceModeSwitchNote(kind: .restored, from: current, to: target, reason: nil, date: Date()))
        }
    }

    /// The person picked a method by hand (an option on the voice screen): it becomes
    /// THEIR choice, and the switch note is answered — it no longer explains anything.
    func userChose(_ mode: VoiceRecognitionMode) {
        defaults.set(mode.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
        defaults.set(mode.rawValue, forKey: SettingsKeys.voiceChosenRecognitionMode)
        if note != nil { saveNote(nil) }
    }

    func voiceScreenAppeared() { visibleVoiceScreens += 1 }
    func voiceScreenDisappeared() { visibleVoiceScreens = max(0, visibleVoiceScreens - 1) }

    /// The voice screen is on display in the active app: what changes there is already seen on it,
    /// so a toast would repeat it. Read by the local model download notice as well.
    var voiceScreenOnDisplay: Bool { visibleVoiceScreens > 0 && NSApp.isActive }

    // MARK: - Inputs

    private var currentMode: VoiceRecognitionMode {
        VoiceRecognitionMode.resolved(stored: defaults.string(forKey: SettingsKeys.voiceRecognitionMode))
    }

    /// Read the same way the dictation path reads it (`refusalBeforeRecording`,
    /// `shouldUseRealtime`): a method the observer calls working must be one dictation can use.
    private func availability() -> VoiceModeAvailability {
        let store = APIKeyStore.shared
        let recognitionKey = store.entry(for: store.currentSelection(for: .voiceToText))
        return VoiceModeAvailability(
            keysKnown: !store.keysUnknown,
            hasRecognitionKey: recognitionKey != nil,
            recognitionKeyIsOpenAI: recognitionKey?.provider == .openai,
            localModel: Self.localModel(state: LocalTranscriber.shared.state,
                                        onDisk: LocalTranscriber.isDownloadedOnDisk))
    }

    /// A failed load counts as "unsettled" even with files on disk: dictation refuses after it
    /// (`refusalBeforeRecording`), so it is not a target, and it isn't "missing" either.
    static func localModel(state: LocalTranscriber.State, onDisk: Bool) -> VoiceModeAvailability.LocalModel {
        switch state {
        case .ready:       return .usable
        case .downloading: return .unsettled
        case .failed:      return .unsettled
        case .notLoaded:   return onDisk ? .usable : .missing
        }
    }

    // MARK: - Applying and telling

    private func apply(_ change: VoiceModeSwitchNote) {
        defaults.set(change.to.rawValue, forKey: SettingsKeys.voiceRecognitionMode)
        saveNote(change)
        Log.info(.voice, "Способ распознавания: \(change.kind == .switched ? "переключён" : "возвращён") "
                       + "\(change.from.rawValue) → \(change.to.rawValue)"
                       + (change.reason.map { " (\($0.rawValue))" } ?? ""))
        // On the voice screen the line in the method block already says it.
        if !voiceScreenOnDisplay {
            toastPresenter?.showVoiceInfoToast(message: change.message)
        }
    }

    private func saveNote(_ value: VoiceModeSwitchNote?) {
        note = value
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: SettingsKeys.voiceModeSwitchNote)
        } else {
            defaults.removeObject(forKey: SettingsKeys.voiceModeSwitchNote)
        }
    }

    private static func loadNote(from defaults: UserDefaults) -> VoiceModeSwitchNote? {
        defaults.data(forKey: SettingsKeys.voiceModeSwitchNote)
            .flatMap { try? JSONDecoder().decode(VoiceModeSwitchNote.self, from: $0) }
    }
}

extension VoiceModeSwitchNote {
    /// The note under the option it switched to. The same cause as the toast, without the toast's
    /// lead-in: "Dictation switched to “Insert all at once”…" under the “Insert all at once” row
    /// repeated the row's own name and ran to two lines on the screen it already sits on.
    var rowMessage: String {
        switch kind {
        case .restored:
            return "voice.mode.switch.row.restored".loc
        case .switched:
            switch reason {
            case .liveNeedsOpenAI:     return "voice.mode.switch.row.liveNeedsOpenAI".loc
            case .liveModelCantStream: return "voice.mode.switch.row.liveModel".loc
            case .noRecognitionKey, nil: return "voice.mode.switch.row.noKey".loc
            }
        }
    }

    /// The toast: away from the voice screen it has to name the method it switched to.
    var message: String {
        let title = to.titleKey.loc
        switch kind {
        case .restored:
            return "voice.mode.switch.restored".loc(title)
        case .switched:
            switch reason {
            case .liveNeedsOpenAI:     return "voice.mode.switch.liveNeedsOpenAI".loc(title)
            case .liveModelCantStream: return "voice.mode.switch.liveModel".loc(title)
            case .noRecognitionKey, nil: return "voice.mode.switch.noKey".loc(title)
            }
        }
    }
}

extension VoiceRecognitionMode {
    /// The option title on the voice screen — the switch message names the method the same way.
    var titleKey: String { "voice.mode.\(rawValue)" }
}
