import Foundation
import Testing
@testable import KeylyLogic

/// A short phrase stopped before the first words used to vanish silently.
struct LiveStopRecoveryTests {

    /// A tone of the given mean loudness; `amplitude` 0 = digital silence.
    private func pcm(_ parts: [(seconds: Double, amplitude: Int16)]) -> Data {
        var samples: [Int16] = []
        for part in parts {
            let count = Int(part.seconds * Double(LiveStopRecovery.sampleRate))
            for i in 0..<count { samples.append(i % 2 == 0 ? part.amplitude : -part.amplitude) }
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    @Test("Короткая фраза без пришедших слов распознаётся целиком")
    func shortPhraseIsRecognized() {
        let audio = pcm([(0.5, 20), (0.4, 1500), (0.3, 20)])
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: audio) == .recognizeWhole)
    }

    @Test("Тихо сказанная фраза не теряется (уровни сняты с микрофона MacBook)")
    func quietPhraseIsRecognized() {
        let audio = pcm([(0.8, 35), (0.4, 170), (0.5, 35)])
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: audio) == .recognizeWhole)
    }

    @Test("Слова уже пришли — второго распознавания нет, фраза не вставится дважды")
    func arrivedWordsAreNotDoubled() {
        let audio = pcm([(2, 1500)])
        #expect(LiveStopRecovery.decide(heardWords: true, pcm: audio) == .keepTyped)
    }

    @Test("Случайное нажатие ничего не отправляет, даже громкое")
    func accidentalPress() {
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: pcm([(0.3, 3000)])) == .accidentalPress)
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: Data()) == .accidentalPress)
    }

    @Test("Тишина и шум комнаты — «не расслышано», а не выдуманный текст")
    func silence() {
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: pcm([(3, 0)])) == .nothingHeard)
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: pcm([(3, 60)])) == .nothingHeard)
    }

    @Test("Щелчок клавиши среди тишины речью не считается")
    func clickIsNotSpeech() {
        let audio = pcm([(1, 20), (0.05, 8000), (1, 20)])
        #expect(LiveStopRecovery.decide(heardWords: false, pcm: audio) == .nothingHeard)
    }
}
