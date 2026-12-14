import Foundation

/// Which catalog line each local-model surface shows. A PURE type: keys and arguments only, the
/// app localizes them.
///
/// One home for the wording, because the same event reaches four surfaces — the hotkey (badge or
/// toast), the "Local model" row, the wizard step and the toast at the end of a download — and
/// before this each surface named it its own way: the hotkey said "failed", the row said "not
/// downloaded", the wizard said nothing.
enum LocalModelWording {

    /// A catalog key plus its `%@` arguments, already formatted.
    struct Line: Equatable {
        let key: String
        var arguments: [String] = []
        /// Sizes in bytes, substituted after `arguments`. Kept as numbers, not text: the units
        /// (such as "GB") follow the language chosen in Keyly, and only the app runtime knows it.
        var sizes: [Int64] = []
    }

    /// How the hotkey answers a press it doesn't record on.
    enum PressNotice: Equatable {
        /// Recording starts — nothing to say.
        case none
        /// A short line at the caret (≤ `BadgeText.maxCharacters`); `number` fills its `%lld`.
        case badge(key: String, number: Int?)
        /// A longer message at the top: the download started and what comes next.
        case infoToast(Line)
        /// A longer message with a reason, clickable to the voice screen.
        case errorToast(Line)
    }

    static func notice(for outcome: LocalModelPress.Outcome) -> PressNotice {
        switch outcome {
        // The hotkey's retry from disk records at once, like a model already in place.
        case .proceed, .retryFromDisk:
            return .none
        // The badge holds 34 characters: "not downloaded — downloading (about 500 MB), will say
        // when it's ready" does not fit, and a cut status reads like debug output.
        case .startDownload:
            return .infoToast(Line(key: "toast.localModel.downloading"))
        case .downloading(let progress):
            return .badge(key: "badge.localModelDownloading", number: Int((progress * 100).rounded()))
        case .retryLater(let seconds):
            return .badge(key: "badge.localModelRetryLater", number: seconds)
        case .failedOnDisk:
            return .badge(key: "badge.localModelNotStarted", number: nil)
        case .offline:
            return .badge(key: "badge.localModelOffline", number: nil)
        case .noSpace(let required, let available):
            return .errorToast(toast(for: .noSpace(requiredBytes: required, availableBytes: available)))
        }
    }

    /// The short status inside the model row and on the wizard step, next to "Retry".
    static func status(for failure: LocalModelFailure) -> Line {
        switch failure {
        case .download:                   return Line(key: "voice.model.failed")
        case .noSpace(let required, let available):
            return Line(key: "voice.model.noSpace.short", sizes: [required, available])
        case .offline:                    return Line(key: "voice.model.offline")
        case .loadFromDisk:               return Line(key: "voice.model.notStarted")
        case .interrupted:                return Line(key: "voice.model.interrupted")
        }
    }

    /// The note under the "Local model" option: the cause and what helps. "Retry" is promised
    /// only together with what has to change first — on a full disk it alone does nothing.
    static func note(for failure: LocalModelFailure) -> Line {
        switch failure {
        case .download:     return Line(key: "voice.mode.onDevice.failed")
        case .noSpace:      return Line(key: "voice.mode.onDevice.noSpace")
        case .offline:      return Line(key: "voice.mode.onDevice.offline")
        case .loadFromDisk: return Line(key: "voice.mode.onDevice.failedOnDisk")
        case .interrupted:  return Line(key: "voice.mode.onDevice.interrupted")
        }
    }

    /// The toast with the reason: a download that broke, or a press that could not start one.
    static func toast(for failure: LocalModelFailure) -> Line {
        switch failure {
        case .download(.network), .offline:
            return Line(key: "toast.localModel.failed.network")
        case .download(.server):
            return Line(key: "toast.localModel.failed.server")
        case .download(.other), .loadFromDisk, .interrupted:
            return Line(key: "toast.localModel.failed.other")
        case .noSpace(let required, let available):
            return Line(key: "toast.localModel.noSpace", sizes: [required, available])
        }
    }

    /// The toast when the download finished.
    static let readyToast = Line(key: "toast.localModel.ready")

    // MARK: - Overview "Readiness" row

    /// The one button of the Overview row. The same three actions the model row on the voice screen
    /// and the wizard step have, under the same names.
    enum ReadinessAction: Equatable {
        case download
        case stop
        case retry
    }

    /// What the Overview row says while the chosen local model is missing, and its button.
    struct ReadinessRow: Equatable {
        let hint: Line
        let action: ReadinessAction
        /// 0…1 while downloading — the row draws the bar the voice screen draws.
        var progress: Double? = nil
    }

    /// The Overview row for the local model, or `nil` when the model is ready.
    ///
    /// The row used to say "the download starts on the Voice screen" next to "Open" — and opening
    /// the screen started nothing: a newcomer then had to find "Download" by themselves. A missing
    /// model should be named and downloaded, so the row downloads it itself and shows how far it got.
    static func readinessRow(for state: LocalModelState) -> ReadinessRow? {
        switch state {
        case .ready:
            return nil
        case .notLoaded:
            return ReadinessRow(hint: Line(key: "overview.check.voiceMode.hint.model"), action: .download)
        case .downloading(let progress):
            let percent = String(Int((min(max(progress, 0), 1) * 100).rounded(.down)))
            return ReadinessRow(hint: Line(key: "overview.check.voiceMode.hint.downloading", arguments: [percent]),
                                action: .stop, progress: progress)
        case .failed(let failure):
            return ReadinessRow(hint: status(for: failure), action: .retry)
        }
    }

    // MARK: - Wizard

    /// The line under "Later" on the wizard's model step. It names the REAL voice shortcut: "the
    /// first dictation" read as "the first dictation works, just slower", and the press then
    /// recorded nothing. Without a shortcut a press can't start anything, so the line
    /// names the button that can.
    static func laterHint(voiceShortcut: String?) -> Line {
        guard let voiceShortcut, !voiceShortcut.isEmpty else { return Line(key: "wizard.model.laterHint.noShortcut") }
        return Line(key: "wizard.model.laterHint", arguments: [voiceShortcut])
    }

}
