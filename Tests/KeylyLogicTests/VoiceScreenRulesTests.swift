import Testing
@testable import KeylyLogic

/// The "Voice" screen's mode × row table (three steps).
@Suite("VoiceScreenRules — таблица «способ × строка» экрана «Голос»")
struct VoiceScreenRulesTests {

    @Test("Ключ распознавания погашен только в «Локальной модели»")
    func recognitionRow() {
        #expect(VoiceScreenRules.recognitionRow(mode: .onDevice)
                == .dimmed(reasonKey: "voice.recognitionKey.notNeeded"))
        #expect(VoiceScreenRules.recognitionRow(mode: .cloudBatch) == .live)
        #expect(VoiceScreenRules.recognitionRow(mode: .cloudLive) == .live)
    }

    @Test("Claude в распознавании нет нигде; «Печатать на лету» — только OpenAI")
    func recognitionProviders() {
        for mode in VoiceRecognitionMode.allCases {
            #expect(!VoiceScreenRules.recognitionProviders(mode: mode).contains(.anthropic))
        }
        #expect(VoiceScreenRules.recognitionProviders(mode: .cloudLive) == [.openai])
        #expect(Set(VoiceScreenRules.recognitionProviders(mode: .cloudBatch)) == [.openai, .gemini])
        #expect(Set(VoiceScreenRules.recognitionProviders(mode: .onDevice)) == [.openai, .gemini])
    }

    @Test("«Как у распознавания» в «Локальной модели» не предлагается")
    func inherit() {
        #expect(!VoiceScreenRules.processingOffersInherit(mode: .onDevice))
        #expect(VoiceScreenRules.processingOffersInherit(mode: .cloudBatch))
        #expect(VoiceScreenRules.processingOffersInherit(mode: .cloudLive))
    }

    @Test("Ключ обработки гаснет на «Как сказал», пока ключ есть; без ключа — путь к «Причесать»")
    func processingRow() {
        #expect(VoiceScreenRules.processingRow(level: .verbatim, hasProcessingKey: true)
                == .dimmed(reasonKey: "voice.model.needsPolish"))
        #expect(VoiceScreenRules.processingRow(level: .verbatim, hasProcessingKey: false) == .live)
        #expect(VoiceScreenRules.processingRow(level: .tidy, hasProcessingKey: true) == .live)
        #expect(VoiceScreenRules.processingRow(level: .rewrite, hasProcessingKey: false) == .live)
    }

    @Test("Полоса модели: всегда при «Локальной модели», в облаке — только скачивание или файлы на диске")
    func modelStrip() {
        let states: [LocalModelState] = [.notLoaded, .downloading(progress: 0.4), .ready, .failed(.offline)]
        for state in states {
            #expect(VoiceScreenRules.showsModelStrip(mode: .onDevice, state: state, filesOnDisk: false))
        }
        for mode in [VoiceRecognitionMode.cloudBatch, .cloudLive] {
            #expect(!VoiceScreenRules.showsModelStrip(mode: mode, state: .notLoaded, filesOnDisk: false))
            #expect(VoiceScreenRules.showsModelStrip(mode: mode, state: .notLoaded, filesOnDisk: true))
            #expect(VoiceScreenRules.showsModelStrip(mode: mode, state: .downloading(progress: 0.1), filesOnDisk: false))
            #expect(VoiceScreenRules.showsModelStrip(mode: mode, state: .ready, filesOnDisk: true))
            #expect(!VoiceScreenRules.showsModelStrip(mode: mode, state: .failed(.noSpace(requiredBytes: 2, availableBytes: 1)),
                                                      filesOnDisk: false))
        }
    }
}
