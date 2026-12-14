import Testing
@testable import KeylyLogic

/// A wrong rule here fails silently: the card either nags about a step that is done or hides
/// one that is not — and for voice it could offer a key to someone who chose the local model.
struct FirstStepsTests {

    private func input(layoutTried: Bool = false,
                       voiceIsLocal: Bool = true,
                       localModelReady: Bool = false,
                       hasRecognitionKey: Bool = false,
                       hasAnyAIKey: Bool = false) -> FirstStepsInput {
        FirstStepsInput(layoutTried: layoutTried,
                        voiceIsLocal: voiceIsLocal,
                        localModelReady: localModelReady,
                        hasRecognitionKey: hasRecognitionKey,
                        hasAnyAIKey: hasAnyAIKey)
    }

    @Test("Новичок: все три шага впереди, в постоянном порядке")
    func freshInstallHasAllSteps() {
        #expect(FirstSteps.remaining(input()) == [.layout, .voice, .aiKey])
    }

    @Test("Всё сделано — список пуст, карточки нет")
    func allDone() {
        #expect(FirstSteps.remaining(input(layoutTried: true, localModelReady: true, hasAnyAIKey: true)).isEmpty)
    }

    @Test("Локальный способ: голос готов только по модели на диске, ключ распознавания не считается")
    func localVoiceDependsOnModelOnly() {
        #expect(FirstSteps.remaining(input(voiceIsLocal: true, localModelReady: false, hasRecognitionKey: true))
            .contains(.voice))
        #expect(!FirstSteps.remaining(input(voiceIsLocal: true, localModelReady: true, hasRecognitionKey: false))
            .contains(.voice))
    }

    @Test("Облачный способ: голос готов только по ключу распознавания, модель не считается")
    func cloudVoiceDependsOnKeyOnly() {
        #expect(FirstSteps.remaining(input(voiceIsLocal: false, localModelReady: true, hasRecognitionKey: false))
            .contains(.voice))
        #expect(!FirstSteps.remaining(input(voiceIsLocal: false, localModelReady: false, hasRecognitionKey: true))
            .contains(.voice))
    }

    @Test("Ключ AI и раскладка независимы от голоса")
    func otherStepsIndependent() {
        #expect(FirstSteps.remaining(input(layoutTried: true)) == [.voice, .aiKey])
        #expect(FirstSteps.remaining(input(hasAnyAIKey: true)) == [.layout, .voice])
    }

    @Test("Голос выключен — шага «Голос» нет вовсе, счётчик из двух")
    func voiceOffDropsTheStep() {
        var i = input(voiceIsLocal: true, localModelReady: false)
        i.voiceEnabled = false
        #expect(FirstSteps.steps(i) == [.layout, .aiKey])
        #expect(FirstSteps.remaining(i) == [.layout, .aiKey])
        #expect(FirstSteps.steps(input()) == [.layout, .voice, .aiKey])
    }

    @Test("Карточка: пока есть несделанное, не скрыта и ключи прочитаны")
    func cardVisibility() {
        let fresh = input()
        let done = input(layoutTried: true, localModelReady: true, hasAnyAIKey: true)
        #expect(FirstSteps.showsCard(fresh, hidden: false, keysUnknown: false))
        #expect(!FirstSteps.showsCard(fresh, hidden: true, keysUnknown: false))
        #expect(!FirstSteps.showsCard(fresh, hidden: false, keysUnknown: true))
        #expect(!FirstSteps.showsCard(done, hidden: false, keysUnknown: false))
    }

    @Test("Всё сделано впервые — карточка уходит насовсем, но только на известном списке ключей")
    func cardRetiresOnceAllDone() {
        let fresh = input()
        let done = input(layoutTried: true, localModelReady: true, hasAnyAIKey: true)
        #expect(FirstSteps.retiresCard(done, hidden: false, keysKnown: true))
        #expect(!FirstSteps.retiresCard(fresh, hidden: false, keysKnown: true))
        // The keychain wasn't read or gave no keys — such a list can't be judged.
        #expect(!FirstSteps.retiresCard(done, hidden: false, keysKnown: false))
        // Already hidden — nothing to write.
        #expect(!FirstSteps.retiresCard(done, hidden: true, keysKnown: true))
    }

    @Test("Раскладка опробована: флаг или прошлые переключения до обновления")
    func layoutTriedFromFlagOrCounter() {
        #expect(!FirstSteps.layoutTried(flag: false, layoutSwitches: 0))
        #expect(FirstSteps.layoutTried(flag: true, layoutSwitches: 0))
        #expect(FirstSteps.layoutTried(flag: false, layoutSwitches: 3))
    }
}
