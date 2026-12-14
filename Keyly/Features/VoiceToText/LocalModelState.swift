import Foundation

/// What went wrong with the local model. A PURE type: the press decision, the voice screen and
/// the toast all read it, and each says something different for each case.
///
/// It used to be one `.failed(String)` for three unrelated things — a download that broke, a full
/// disk and a model that would not start from disk. The hotkey then said "the local model failed"
/// when nothing was on disk at all, and the row offered "Retry" to someone who first had to free
/// half a gigabyte.
enum LocalModelFailure: Equatable {
    /// Why a network download broke. Only what the error really tells apart.
    enum DownloadCause: Equatable {
        /// The connection dropped or never came up.
        case network
        /// The download server answered, but not with the files.
        case server
        /// Saving or preparing the files failed.
        case other
    }

    /// The download started and broke.
    case download(DownloadCause)
    /// Not enough free space — both numbers, so the person knows how much to clear.
    case noSpace(requiredBytes: Int64, availableBytes: Int64)
    /// No network when the download was asked for: nothing started.
    case offline
    /// The files are on disk, but the model did not come up from them.
    case loadFromDisk
    /// The app quit while the download was running: seen at the next launch.
    case interrupted
}

/// The local model's state for the whole product: dictation, the voice screen, the wizard.
enum LocalModelState: Equatable {
    case notLoaded
    case downloading(progress: Double)
    case ready
    case failed(LocalModelFailure)

    var isReady: Bool { if case .ready = self { return true }; return false }
    var isBusy: Bool { if case .downloading = self { return true }; return false }

    /// The same state with the download percent dropped. The settings window redraws on THIS, not
    /// on every percent: the package reports progress many times a second, and the whole window
    /// redrawn at that rate is wasted work — while without any redraw the Overview card, the
    /// module header and the try-out kept saying "not downloaded" after the download had finished.
    var withoutProgress: LocalModelState {
        if case .downloading = self { return .downloading(progress: 0) }
        return self
    }

    /// The state right after launch. A download that was running when the app quit leaves a
    /// mark; without it the promise "will say when it's ready" silently never came true, and the
    /// row went back to plain "not downloaded" as if nothing had been started.
    static func atLaunch(downloadWasInFlight: Bool, filesOnDisk: Bool) -> LocalModelState {
        downloadWasInFlight && !filesOnDisk ? .failed(.interrupted) : .notLoaded
    }
}
