import Combine
import FluidAudio
import Foundation

/// Local speech recognition with Parakeet TDT v3 — a prototype for MEASUREMENT.
///
/// What matters here is the process, not the code: "Parakeet v3 prototype → measure Russian → decide".
/// The model officially supports Russian (25 European languages), with a stated WER of 5.51 % on
/// Fleurs and 3.00 % on CoVoST. Whether it is usable IN PRACTICE is decided by comparing its output
/// with the cloud on real speech: the model card numbers were not measured on this microphone or diction.
///
/// State is exposed (`state`) because the model weighs hundreds of megabytes and is downloaded over
/// the network: a silent wait the first time looks like a hung feature.
@MainActor
final class LocalTranscriber: ObservableObject {

    static let shared = LocalTranscriber()

    /// The state lives in a pure type (`LocalModelState`): the press decision and its tests read it
    /// without this class and its package.
    typealias State = LocalModelState

    @Published private(set) var state: State

    /// How a NETWORK download ended — the press promised to say so. Loading files that are already
    /// on disk is not reported: it is seconds and happens by itself at the first dictation.
    let downloadFinished = PassthroughSubject<LocalModelDownloadResult, Never>()

    /// Where the package keeps model files. One home for the path — it is needed by the
    /// "Show in Finder" button, the free-space check, the "is it downloaded" check, warm-up,
    /// download and "Delete".
    static var modelDirectory: URL {
        #if DEBUG
        // Debug-only override for live checks: without it a trial download writes ~470 MB into
        // the SAME folder the installed Keyly reads (no sandbox), and the person's own copy starts
        // treating the local model as ready. `KEYLY_` makes the run a tool run as well, so it
        // neither reads nor writes real keys.
        if let override = ProcessInfo.processInfo.environment["KEYLY_MODEL_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FluidAudio", isDirectory: true)
    }

    /// The folder of EXACTLY the model the current package version loads.
    ///
    /// The name is hardcoded in `FluidAudio` (`Repo.parakeet` → `parakeet-tdt-0.6b-v3-coreml`) and has
    /// changed across package updates: a machine may still have `parakeet-tdt-0.6b-v3` from the
    /// previous version next to it — "two 450 MB models", of which only one works.
    private static var currentModelDirectory: URL {
        modelDirectory
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent(LocalModelFiles.currentFolder, isDirectory: true)
    }

    /// Where "Show in Finder" leads — to the model's OWN folder, not the `FluidAudio` root.
    /// Opening the root showed two folders instead of one: the product showed something other
    /// than what the line next to the button was talking about.
    static var modelFolderForFinder: URL { currentModelDirectory }

    /// The model is DOWNLOADED: a complete set of files of the right version is on disk. This is NOT
    /// the same as `state.isReady`, which means "loaded into RAM and ready to accept audio".
    ///
    /// The SET is checked, not "the folder is not empty": based on a non-empty folder the product once
    /// declared the model ready, showed "Model ready" and "Show in Finder", and then refused to record.
    /// The folder held two folders of different versions, and "something is there, so it works"
    /// was an assumption, not a check.
    static var isDownloadedOnDisk: Bool {
        let present = (try? FileManager.default.contentsOfDirectory(
            atPath: currentModelDirectory.path)) ?? []
        return LocalModelFiles.isComplete(present: Set(present))
    }

    /// Loads an already downloaded model into memory. DOWNLOADS NOTHING: if the set is not on disk,
    /// it returns immediately.
    ///
    /// Called at startup and when local mode is selected. Without it the model was loaded only by
    /// the "Download" button, so after EVERY app restart the product considered it missing — and
    /// told the user so only AFTER they had spoken a long phrase.
    func warmUpIfDownloaded() async {
        // Only for someone who ACTUALLY uses local mode. Otherwise a person who once
        // downloaded the model to compare and went back to the cloud would pay almost a gigabyte
        // of memory and a second of startup on every launch — forever.
        let mode = VoiceRecognitionMode.resolved(stored: UserDefaults.standard.string(forKey: SettingsKeys.voiceRecognitionMode))
        guard mode == .onDevice else { return }
        guard Self.isDownloadedOnDisk, !state.isReady, !state.isBusy else { return }
        Log.info(.voice, "Локальная модель: файлы на диске есть — поднимаем в память без скачивания")
        // Stay silent in the UI on failure: this is background warm-up, not a user action. The
        // next hotkey press tries once more by itself (`LocalModelPress.Outcome.retryFromDisk`).
        await loadFromDisk(generation: loads.generation)
    }

    /// Loads the set already on disk into memory. NEVER downloads.
    ///
    /// Loads from the model folder itself (`load(from:)` = the package's `loadFromCache` with our
    /// path, so the debug folder override reaches it). `downloadAndLoad` is not used here: with a
    /// corrupted file INSIDE `.mlmodelc` it wipes the folder and downloads almost half a gigabyte —
    /// silently, although downloading must happen only when asked (reproduced: removing one
    /// `coremldata.bin` triggered a 450 MB download without asking).
    private func loadFromDisk(generation: Int) async {
        do {
            let models = try await AsrModels.load(from: Self.currentModelDirectory, version: .v3)
            let manager = AsrManager(config: .default)
            try await manager.initialize(models: models)
            guard loads.generation == generation else { return }
            self.manager = manager
            hotkeyRetriedFromDisk = false
            state = .ready
            Log.info(.voice, "Локальная модель готова")
        } catch {
            guard loads.generation == generation else { return }
            Log.warn(.voice, "Локальная модель: подъём с диска не удался (\(LogSanitizer.sanitize(String(describing: error)))) — комплект на диске неполон или повреждён")
            state = .failed(.loadFromDisk)
        }
    }

    /// Whether local mode can be used. Files are in place — then yes: loading into memory
    /// happens on its own at the first dictation (`transcribe` calls `prepare`).
    /// Loading the model into memory at startup just to show the right state is not allowed —
    /// that is hundreds of megabytes for everyone who merely opened settings.
    var isUsable: Bool { state.isReady || Self.isDownloadedOnDisk }

    /// How much the model TAKES on disk right now — measured, not a constant from text.
    ///
    /// The constant was wrong twice in a row: "~480 MB" was left over from an old model version, and
    /// "~900 MB" came from measuring a folder that also held a copy from a previous package release.
    /// The user opens Finder and sees a different number — after the second time they stop
    /// trusting the other labels too. We measure what is there.
    static func downloadedBytes() -> Int64? {
        let dir = currentModelDirectory
        guard let walker = FileManager.default.enumerator(
            at: dir, includingPropertiesForKeys: [.totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]) else { return nil }
        var total: Int64 = 0
        for case let url as URL in walker {
            let size = (try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?
                .totalFileAllocatedSize ?? 0
            total += Int64(size)
        }
        return total > 0 ? total : nil
    }

    /// `AsrManager` is the package's actor; we keep a reference so the model isn't loaded per request
    /// (loading takes seconds and hundreds of megabytes of memory).
    private var manager: AsrManager?
    /// The current load. A second call WAITS for it instead of bailing out: the model downloads for
    /// minutes, and dictations made in that window would otherwise silently lose their result — even
    /// though the model would be ready seconds later. "Stop" and "Delete" move its generation on, so
    /// a cancelled load that still finishes later writes neither state nor news, and the next load
    /// waits until the cancelled one has ended (`ModelLoadSlot`).
    private let loads = ModelLoadSlot()
    /// The hotkey already made its one automatic retry of a model that failed to start from disk.
    /// Without the retry one failed warm-up at launch refused every press until "Retry" on the
    /// screen; without the limit a broken set would be reloaded on every
    /// press. Cleared once the model comes up.
    private var hotkeyRetriedFromDisk = false
    /// When it is OK to retry after a failure. Without a pause every next dictation would restart a
    /// multi-hundred-megabyte load from scratch — a retry storm that would make the measurement itself
    /// look like "the model always fails and is slow". Only the hotkey keeps it: a click on
    /// "Retry" is a deliberate request (`LocalModelPress.Trigger`).
    private var retryNotBefore: Date?
    private static let retryCooldown: TimeInterval = 60

    private init() {
        let defaults = UserDefaults.standard
        let filesOnDisk = Self.isDownloadedOnDisk
        let wasInFlight = defaults.bool(forKey: SettingsKeys.localModelDownloadInFlight)
        state = LocalModelState.atLaunch(downloadWasInFlight: wasInFlight, filesOnDisk: filesOnDisk)
        // The mark is kept until a new download starts or the person stops it: the row says
        // "didn't finish" after every restart until something is done about it.
        if wasInFlight && filesOnDisk { defaults.removeObject(forKey: SettingsKeys.localModelDownloadInFlight) }
        if case .failed(.interrupted) = state {
            Log.warn(.voice, "Локальная модель: прошлое скачивание оборвалось вместе с программой — файлов нет")
        }
    }

    /// Forget the downloaded model: the files have already been deleted externally, and state must reflect that.
    ///
    /// Without a reset the product would keep considering the model ready and route to local
    /// recognition that no longer exists — the failure would come only after the spoken phrase.
    func forgetDownloadedModel() {
        dropCurrentLoad()
        // Release the model itself too: otherwise almost a gigabyte stayed in memory until the next
        // successful load, even though the user had already deleted the files.
        manager = nil
        state = .notLoaded
        // A model that lay on disk without being loaded was already `.notLoaded`: the state didn't
        // change, and the window kept offering "Record a phrase" for files that were gone.
        NotificationCenter.default.post(name: Self.filesChanged, object: nil)
    }

    /// The model files appeared or went while the state may stay the same.
    static let filesChanged = Notification.Name("localModelFilesChanged")

    // MARK: - Download

    /// The one way a download starts: the dictation hotkey, picking "Local model", "Download",
    /// "Retry", the wizard's "Download now". Opening settings and launching the app never call it.
    ///
    /// Returns what happened, never silently nothing: the caller tells the person — "downloading",
    /// "retry in N s", "no space: X needed, Y free". Does NOT wait for the download: the hotkey
    /// answers at once and holds no operation lock (it once waited, and voice hung for minutes
    /// with nothing on screen).
    @discardableResult
    func startDownload(_ trigger: LocalModelPress.Trigger) -> LocalModelPress.Outcome {
        let situation = LocalModelPress.Situation(
            filesOnDisk: Self.isDownloadedOnDisk,
            state: state,
            retryNotBefore: retryNotBefore,
            now: Date(),
            offline: NetworkReachability.shared.isDefinitelyOffline,
            availableBytes: DiskSpace.availableBytes(at: Self.spaceProbeDirectory),
            hotkeyRetriedFromDisk: hotkeyRetriedFromDisk)
        let outcome = LocalModelPress.decide(situation, trigger: trigger)
        switch outcome {
        case .startDownload:
            beginLoad()
        case .retryFromDisk:
            // The press records at once; recognition waits for this load (`prepare`).
            hotkeyRetriedFromDisk = true
            Log.info(.voice, "Локальная модель: не поднялась с диска — хоткей пробует ещё раз (одна попытка)")
            beginLoad(fromDiskOnly: true)
        case .noSpace(let required, let available):
            // In the state too, so the model row shows the numbers — not "Retry" that can't help.
            Log.warn(.voice, "Локальная модель: не хватает места, нужно \(required), есть \(available) — скачивание не начато")
            state = .failed(.noSpace(requiredBytes: required, availableBytes: available))
        case .offline:
            Log.warn(.voice, "Локальная модель: сети нет — скачивание не начато")
            state = .failed(.offline)
        case .retryLater(let seconds):
            Log.info(.voice, "Локальная модель: прошлое скачивание упало, повтор по хоткею через \(seconds) с")
        case .proceed, .downloading, .failedOnDisk:
            break
        }
        return outcome
    }

    /// "Stop": the download is cancelled and the files it left are not trusted.
    ///
    /// The package's network calls are `URLSession` async calls, which end with a cancellation
    /// error once the task is cancelled; on that error the package deletes the half-downloaded
    /// model folder itself (`DownloadUtils.loadModels`), so the next start downloads from the
    /// beginning. The state goes back at once — a late end of the cancelled task is ignored, and a
    /// "Download" pressed right away begins only after that task has ended (`ModelLoadSlot`).
    func cancelDownload() {
        guard state.isBusy, loads.isRunning else { return }
        dropCurrentLoad()
        retryNotBefore = nil
        state = .notLoaded
        Log.info(.voice, "Локальная модель: скачивание остановлено человеком")
    }

    /// Loads the model from disk into memory. NEVER downloads: without the files on disk it returns
    /// at once. Downloading is `startDownload`'s job alone — a dictation, the try-out or a debug
    /// comparison must not quietly pull half a gigabyte.
    /// A repeated call during loading WAITS for the same task instead of starting a second one.
    func prepare() async {
        if loads.isRunning { await loads.wait(); return }
        guard !state.isReady, Self.isDownloadedOnDisk else { return }
        beginLoad()
        await loads.wait()
    }

    /// Free space is measured on the nearest folder that exists: the model folder may not yet.
    private static var spaceProbeDirectory: URL {
        var url = modelDirectory
        while !FileManager.default.fileExists(atPath: url.path), url.pathComponents.count > 1 {
            url.deleteLastPathComponent()
        }
        return url
    }

    /// `fromDiskOnly` — the hotkey's retry: the set on disk is loaded through the loader that never
    /// downloads, so a broken set can't quietly pull half a gigabyte from a press.
    private func beginLoad(fromDiskOnly: Bool = false) {
        guard !loads.isRunning else { return }
        let fromNetwork = !fromDiskOnly && !Self.isDownloadedOnDisk
        if fromNetwork { UserDefaults.standard.set(true, forKey: SettingsKeys.localModelDownloadInFlight) }
        state = .downloading(progress: 0)
        loads.start { generation in
            if fromDiskOnly {
                await self.loadFromDisk(generation: generation)
            } else {
                await self.load(generation: generation, fromNetwork: fromNetwork)
            }
        }
    }

    private func dropCurrentLoad() {
        loads.stop()
        UserDefaults.standard.removeObject(forKey: SettingsKeys.localModelDownloadInFlight)
    }

    /// Number of load steps: the package downloads four model files one by one, then compiles.
    /// The number is hardcoded in the package (`AsrModels.download` iterates preprocessor/encoder/decoder/
    /// joint), and there is no external way to get it — if the version changes the bar will drift in
    /// pace but not break: the end is still forced to 100 % once loading actually finishes.
    private static let downloadStages = 5

    private func load(generation: Int, fromNetwork: Bool) async {
        Log.info(.voice, "Локальная модель: \(fromNetwork ? "скачивание" : "подъём с диска") Parakeet v3")
        do {
            // The package reports the fraction SEPARATELY FOR EACH file and resets it to zero on the next.
            // Showing that as is would run the bar from 0 to 100 four times — it reads as a loop.
            // We compute an overall fraction, detecting the transition by the value dropping.
            let tracker = ProgressTracker()
            let models = try await AsrModels.downloadAndLoad(to: Self.currentModelDirectory,
                                                             version: .v3) { [weak self] p in
                let overall = tracker.advance(to: p.fractionCompleted, stages: Self.downloadStages)
                Task { @MainActor in
                    guard let self, self.loads.generation == generation,
                          case .downloading = self.state else { return }
                    self.state = .downloading(progress: overall)
                }
            }
            let manager = AsrManager(config: .default)
            try await manager.initialize(models: models)
            guard loads.generation == generation else {
                Log.info(.voice, "Локальная модель: остановленная загрузка всё же завершилась — результат отброшен")
                return
            }
            self.manager = manager
            retryNotBefore = nil
            hotkeyRetriedFromDisk = false
            UserDefaults.standard.removeObject(forKey: SettingsKeys.localModelDownloadInFlight)
            state = .ready
            Log.info(.voice, "Локальная модель готова")
            if fromNetwork { downloadFinished.send(.ready) }
        } catch {
            guard loads.generation == generation else { return }   // stopped by the person: not a failure
            let message = LogSanitizer.sanitize(String(describing: error))
            let failure: LocalModelFailure = fromNetwork ? .download(Self.cause(of: error)) : .loadFromDisk
            UserDefaults.standard.removeObject(forKey: SettingsKeys.localModelDownloadInFlight)
            state = .failed(failure)
            retryNotBefore = Date().addingTimeInterval(Self.retryCooldown)
            Log.error(.voice, "Локальная модель: загрузка не удалась: \(message). Повтор по хоткею не раньше чем через \(Int(Self.retryCooldown)) с")
            if fromNetwork { downloadFinished.send(.failed(failure)) }
        }
    }

    /// Only what the error really tells apart: the connection, the download server, everything else.
    private static func cause(of error: Error) -> LocalModelFailure.DownloadCause {
        if error is URLError || NetworkReachability.shared.isDefinitelyOffline { return .network }
        if error is DownloadUtils.HuggingFaceDownloadError { return .server }
        return .other
    }

    /// Transcribes a file. `nil` means the model isn't ready or recognition failed; the caller then
    /// refuses with the reason — it never sends the recording to the cloud instead (local was
    /// chosen, so speech stays local).
    ///
    /// We do NOT convert audio: the package accepts a URL and converts the format itself. Our own
    /// conversion would be one more place to silently damage the signal and get garbage text instead
    /// of an error — indistinguishable from poor model quality, which is exactly what we are measuring.
    func transcribe(url: URL) async -> Transcript? {
        if !state.isReady { await prepare() }
        guard state.isReady, let manager else { return nil }
        do {
            let started = Date()
            let result = try await manager.transcribe(url)
            let elapsed = Date().timeIntervalSince(started)
            Log.info(.voice, "Локальное распознавание: \(result.text.count) симв. за \(String(format: "%.1f", elapsed)) с")
            return Transcript(text: result.text,
                              confidence: result.confidence,
                              audioDuration: result.duration,
                              processingTime: elapsed)
        } catch {
            Log.error(.voice, "Локальное распознавание не удалось: \(LogSanitizer.sanitize(String(describing: error)))")
            return nil
        }
    }

    /// Merges the package's per-stage fractions into one overall fraction that only grows.
    ///
    /// A bar that jumps backwards is worse than no bar: it reads as "it broke and started over".
    /// So the value here is monotonic, and only actual readiness reaches 100 % — if there turn out
    /// to be more stages than expected, the bar stops at 99 % and waits.
    ///
    /// The class is thread-safe: the package callback arrives on an arbitrary queue.
    private final class ProgressTracker: @unchecked Sendable {
        private let lock = NSLock()
        private var stage = 0
        private var lastFraction = 0.0
        private var lastOverall = 0.0

        func advance(to fraction: Double, stages: Int) -> Double {
            lock.lock(); defer { lock.unlock() }
            // A drop in the fraction means the package moved on to the next file. The 0.05 threshold filters jitter.
            if fraction < lastFraction - 0.05 { stage += 1 }
            lastFraction = fraction
            let raw = (Double(stage) + fraction) / Double(stages)
            lastOverall = max(lastOverall, min(raw, 0.99))
            return lastOverall
        }
    }

    /// Result with metrics — they are the point of the measurement: we need to compare not only
    /// the text but also the speed relative to the cloud.
    struct Transcript: Equatable {
        let text: String
        let confidence: Float
        let audioDuration: TimeInterval
        let processingTime: TimeInterval

        /// How many times faster than real time. <1 means "slower than speech" —
        /// for dictation that is a verdict regardless of text quality.
        var realtimeFactor: Double {
            guard processingTime > 0 else { return 0 }
            return audioDuration / processingTime
        }
    }
}
