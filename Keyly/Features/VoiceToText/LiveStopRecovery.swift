import Foundation

/// What to do when live dictation is stopped and the server has sent no words yet.
///
/// WHY. The first words arrive 2–3 seconds after the start. A short phrase stopped before that
/// used to vanish without a trace: the channel was closed and the recording dropped with it. Now the
/// recording is recognized as a whole — but only when there is speech in it: a recognition model
/// given silence or a click can make a phrase up, and it would land in the person's field.
///
/// Pure: the decision is covered by a test instead of a microphone.
enum LiveStopRecovery {
    enum Decision: Equatable {
        /// Words have already come: what is typed stays, a second recognition would double it.
        case keepTyped
        /// An accidental press: nothing is sent, inserted or said.
        case accidentalPress
        /// Recorded long enough, but nobody spoke: say so, insert nothing.
        case nothingHeard
        /// There is speech and no text for it: recognize the whole recording.
        case recognizeWhole
    }

    static let sampleRate = 24_000
    /// Shorter than any word said on purpose, counting the press and the release.
    static let accidentalSeconds = 0.5
    /// Loudness is judged in pieces of this length: an average over the recording would hide one
    /// short word among pauses.
    static let frameSeconds = 0.03
    /// Mean amplitude of a piece that counts as sound, on the Int16 scale. Measured on a MacBook's
    /// built-in microphone: a quiet room peaks at 58, a quiet phrase at 170–330, a normal one at 640
    /// and more. Kept closer to the room than to speech: a quiet phrase dropped here is lost for good,
    /// while mere noise comes back empty from `gpt-transcribe` (72 short clips of noise, knocks and
    /// typing out of 72). That holds for this model only: on the same clips `gpt-4o-transcribe` and
    /// `whisper-1` made phrases up or repeated the prompt. Repeat the check before changing it.
    static let speechAmplitude = 120.0
    /// How much of the recording must be that loud. A click or a knock lasts less, "да" lasts more.
    static let speechSeconds = 0.12

    /// `heardWords` — the server has sent at least one piece of text, typed or not.
    static func decide(heardWords: Bool, pcm: Data) -> Decision {
        if heardWords { return .keepTyped }
        let samples = pcm.count / MemoryLayout<Int16>.size
        guard Double(samples) / Double(sampleRate) >= accidentalSeconds else { return .accidentalPress }
        return loudSeconds(pcm) >= speechSeconds ? .recognizeWhole : .nothingHeard
    }

    /// Total length of the pieces loud enough to be speech.
    static func loudSeconds(_ pcm: Data) -> Double {
        let frame = Int(Double(sampleRate) * frameSeconds)
        return pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            var loud = 0
            var start = 0
            while start + frame <= samples.count {
                var sum = 0
                for i in start..<(start + frame) { sum += abs(Int(samples[i])) }
                if Double(sum) / Double(frame) >= speechAmplitude { loud += 1 }
                start += frame
            }
            return Double(loud) * frameSeconds
        }
    }
}
