import Foundation

/// What to do when the local model is asked for — by the dictation hotkey or by the person on a
/// screen ("Local model" picked, "Download", "Retry", the wizard's "Download now"). A PURE type.
///
/// The rule: the local model was chosen, so speech stays local. If the model
/// isn't downloaded, say so and download it — never hand the recording to the cloud instead.
///
/// Every outcome is either "go" or an honest reason. The old path had a silent one: in the pause
/// after a failure the download call just returned, and a "downloading" message would have
/// promised something nothing was doing.
enum LocalModelPress {

    /// Who asks. The hotkey is pressed dozens of times a day and keeps the pause after a failure;
    /// a click on the screen is a deliberate request and starts at once.
    enum Trigger: Equatable {
        case hotkey
        case person
    }

    enum Outcome: Equatable {
        /// The model is there: record (files on disk load into memory by themselves).
        case proceed
        /// Nothing on disk and nothing in the way: the download starts now.
        case startDownload
        /// Already downloading.
        case downloading(progress: Double)
        /// The last download broke; the hotkey may retry in this many seconds.
        case retryLater(seconds: Int)
        /// The files are on disk, the model did not start from them, and the hotkey has not retried
        /// yet: load once more from disk and record — recognition waits for that load.
        case retryFromDisk
        /// The files are on disk but the model did not start from them, even on the hotkey's retry.
        case failedOnDisk
        /// No network: nothing can download now.
        case offline
        /// Not enough free space for the download.
        case noSpace(requiredBytes: Int64, availableBytes: Int64)
    }

    struct Situation: Equatable {
        /// The complete set of model files is on disk (`LocalModelFiles.isComplete`).
        var filesOnDisk: Bool
        var state: LocalModelState
        /// Until when the hotkey must not retry a broken download; `nil` = no pause.
        var retryNotBefore: Date?
        var now: Date
        /// The network is definitely absent (unknown counts as present).
        var offline: Bool
        /// Free space where the model goes; `nil` = could not measure.
        var availableBytes: Int64?
        /// The hotkey already made its one retry of the model that failed to start from disk.
        var hotkeyRetriedFromDisk = false
    }

    static func decide(_ s: Situation, trigger: Trigger) -> Outcome {
        switch s.state {
        case .ready:
            return .proceed
        case .downloading(let progress):
            return .downloading(progress: progress)
        case .notLoaded, .failed:
            break
        }

        if s.filesOnDisk {
            guard case .failed = s.state else { return .proceed }
            // A click on "Retry" loads it again.
            guard trigger == .hotkey else { return .startDownload }
            // One failed start (a warm-up at launch, say) used to refuse every press until "Retry"
            // on the screen. The hotkey now tries once by itself; after that it must not record
            // into a model that keeps failing — the refusal would come after the spoken phrase.
            return s.hotkeyRetriedFromDisk ? .failedOnDisk : .retryFromDisk
        }

        if trigger == .hotkey, case .failed = s.state, let until = s.retryNotBefore, s.now < until {
            return .retryLater(seconds: max(1, Int(until.timeIntervalSince(s.now).rounded(.up))))
        }
        // Space before the network: a full disk does not pass by itself, a dropped network does,
        // and the numbers are what the person needs to act.
        if case .notEnough(let required, let available) = DiskSpace.check(availableBytes: s.availableBytes) {
            return .noSpace(requiredBytes: required, availableBytes: available)
        }
        if s.offline { return .offline }
        return .startDownload
    }
}
