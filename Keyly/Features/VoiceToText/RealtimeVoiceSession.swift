import Combine
import Foundation

/// Coordinates the realtime session: microphone → websocket → accumulating completed segments
/// and the current partial. The UI subscribes to the @Published properties.
@MainActor
final class RealtimeVoiceSession: ObservableObject {
    enum State {
        case idle
        case connecting
        case recording
        case finalizing
        case finished
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var completedSegments: [String] = []
    @Published private(set) var partial: String = ""
    @Published private(set) var level: Float = 0.0

    /// Callback for an external observer when the session falls into .failed.
    var onFailed: ((String) -> Void)?

    /// Callback for every delta — for live typing straight into the input field.
    var onDeltaTyped: ((String) -> Void)?

    /// What to show in the UI right now: completed + partial, separated by a space.
    var displayText: String {
        let body = completedSegments.joined(separator: " ")
        if partial.isEmpty { return body }
        return body.isEmpty ? partial : body + " " + partial
    }

    private let client = RealtimeTranscriptionClient()
    private let capture = RealtimeAudioCapture()
    private var tailContinuation: CheckedContinuation<TailOutcome, Never>?
    private var tailDeadline: Task<Void, Never>?

    /// Seconds of audio captured so far — to decide whether a fallback makes sense.
    var capturedSeconds: Double { capture.capturedSeconds }

    /// The recording so far — `LiveStopRecovery` looks for speech in it.
    var capturedPCM: Data { capture.capturedPCM }

    /// Whether the server has sent any text. Not "is anything typed": in a password field the words
    /// come and are deliberately not typed.
    var heardWords: Bool { !partial.isEmpty || !completedSegments.isEmpty }

    /// Dumps the accumulated PCM as a WAV file (for falling back to /audio/transcriptions).
    @discardableResult
    func writeCapturedAudio(to url: URL) -> Bool {
        capture.writeWavFile(to: url)
    }

    init() {
        client.onConnected = { [weak self] in
            guard let self else { return }
            self.state = .recording
        }
        client.onPartial = { [weak self] delta in
            guard let self else { return }
            self.partial += delta
            // Hand the delta out — the manager types it into the field right away.
            self.onDeltaTyped?(delta)
        }
        client.onSegmentCompleted = { [weak self] text in
            guard let self else { return }
            self.partial = ""
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                self.completedSegments.append(trimmed)
            }
            // The recording is one piece: it is cut by our own commit only, so its transcript is
            // the last thing to come.
            if case .finalizing = self.state { self.endTail(.complete) }
        }
        client.onError = { [weak self] error in
            guard let self else { return }
            let msg = (error as? RealtimeTranscriptionClient.ClientError)?.message ?? error.localizedDescription
            self.state = .failed(msg)
            self.onFailed?(msg)
            self.endTail(.failed(msg))
        }
        client.onClosed = { [weak self] in
            guard let self else { return }
            self.capture.stop()
        }

        capture.onSamples = { [weak self] data in
            self?.client.sendAudio(data)
        }
        capture.onLevel = { [weak self] lvl in
            self?.level = lvl
        }
    }

    /// Start. Returns immediately — subscribers get the state via @Published.
    /// `language` — `nil` means "Auto": no language is sent (`RealtimeTranscriptionConfig`).
    func start(apiKey: String, model: String, language: String?) {
        guard case .idle = state else { return }
        state = .connecting
        completedSegments = []
        partial = ""
        level = 0
        client.connect(apiKey: apiKey, model: model, language: language)
        do {
            try capture.start()
        } catch {
            let msg = (error as? RealtimeAudioCapture.CaptureError)?.message ?? error.localizedDescription
            state = .failed(msg)
            onFailed?(msg)
            client.close()
        }
    }

    enum TailOutcome: Equatable {
        /// The server has sent everything it heard.
        case complete
        /// The limit ran out: what has come is all there will be.
        case timedOut
        /// The channel broke while waiting; the message is the one `onFailed` got.
        case failed(String)
        /// Cancelled (Esc) while waiting.
        case cancelled
    }

    /// Stops the microphone and waits for the words still on their way, `limit` seconds at most.
    ///
    /// WHY. Words arrive 0.5–2 seconds behind the speech. The channel used to be closed at the very
    /// moment of the stop, and the end of the phrase was lost: "Когда ты" instead of "Когда ты
    /// приедешь?". The words keep coming through `onDeltaTyped`, appended to what is already typed.
    func finishTail(limit: Double) async -> TailOutcome {
        if case .failed(let message) = state { return .failed(message) }
        state = .finalizing
        capture.stop()
        client.commit()
        return await withCheckedContinuation { cont in
            tailContinuation = cont
            tailDeadline = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.endTail(.timedOut)
            }
        }
    }

    private func endTail(_ outcome: TailOutcome) {
        tailDeadline?.cancel()
        tailDeadline = nil
        guard let cont = tailContinuation else { return }
        tailContinuation = nil
        cont.resume(returning: outcome)
    }

    /// Full cancel — without keeping the text.
    func cancel() {
        capture.stop()
        client.close()
        endTail(.cancelled)
        state = .idle
        completedSegments = []
        partial = ""
        level = 0
    }
}

#if DEBUG
extension RealtimeVoiceSession {
    /// Mock for SwiftUI previews: sets `level`/`state` without a network session.
    static func previewMock(level: Float, state: State) -> RealtimeVoiceSession {
        let session = RealtimeVoiceSession()
        session.level = level
        session.state = state
        return session
    }
}
#endif
