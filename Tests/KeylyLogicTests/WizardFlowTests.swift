import Testing
@testable import KeylyLogic

/// The permissions step lock fails SILENTLY: a wrong condition does not crash, it just lets
/// the user through, and then the product does not work and the user does not know why.
struct WizardFlowTests {

    @Test("Четыре шага: доступы, голос, клавиши, итог")
    func fourSteps() {
        #expect(WizardFlow.steps == [.access, .voice, .keys, .summary])
    }

    // MARK: - Permissions step lock

    @Test("Шаг доступов блокирует ТОЛЬКО Универсальный доступ")
    func accessBlocksOnAccessibilityOnly() {
        #expect(!WizardFlow.canAdvance(from: .access, accessibilityGranted: false),
                "без Универсального доступа не работает НИ ОДНА текстовая функция")
        #expect(WizardFlow.canAdvance(from: .access, accessibilityGranted: true))
    }

    @Test("Остальные шаги не блокируются правами")
    func otherStepsNeverBlock() {
        for step in WizardStep.allCases where step != .access {
            #expect(WizardFlow.canAdvance(from: step, accessibilityGranted: false),
                    "шаг \(step.rawValue) не должен блокироваться правами")
        }
    }

    // MARK: - Navigation

    @Test("Вперёд и назад по порядку, с краёв — некуда")
    func navigation() {
        #expect(WizardFlow.next(after: .access) == .voice)
        #expect(WizardFlow.next(after: .voice) == .keys)
        #expect(WizardFlow.next(after: .keys) == .summary)
        #expect(WizardFlow.next(after: .summary) == nil)
        #expect(WizardFlow.previous(before: .access) == nil)
        #expect(WizardFlow.previous(before: .summary) == .keys)
    }

    @Test("Индикатор: «Шаг N из 4»")
    func position() {
        #expect(WizardFlow.position(of: .access) == (index: 1, total: 4))
        #expect(WizardFlow.position(of: .keys) == (index: 3, total: 4))
        #expect(WizardFlow.position(of: .summary) == (index: 4, total: 4))
    }

    // MARK: - Try-out states

    private func state(ax: Bool = true, restart: Bool = false, mic: Bool = true,
                       mode: VoiceRecognitionMode = .onDevice, model: Bool = true,
                       keysKnown: Bool = true, errorFixKey: Bool = true,
                       recognitionKey: Bool = false, openAI: Bool = false) -> WizardTryOutState {
        WizardTryOutState(accessibilityGranted: ax, needsRestart: restart, microphoneGranted: mic,
                          mode: mode, localModelUsable: model, keysKnown: keysKnown,
                          hasErrorFixKey: errorFixKey, hasRecognitionKey: recognitionKey,
                          recognitionKeyIsOpenAI: openAI)
    }

    @Test("Всё готово — ни одна проба не говорит о помехе")
    func allReady() {
        let s = state()
        #expect(WizardFlow.sharedBlocker(s) == nil)
        for tryOut in WizardTryOut.allCases {
            #expect(WizardFlow.rowBlocker(tryOut, shortcutSet: true, s) == nil)
        }
    }

    @Test("Нет Универсального доступа — одна общая строка, а не три")
    func noAccessibilityIsShared() {
        #expect(WizardFlow.sharedBlocker(state(ax: false)) == .noAccessibility)
        #expect(WizardFlow.sharedBlocker(state(ax: false, restart: true)) == .noAccessibility,
                "доступа нет вовсе — о перезапуске говорить рано")
        #expect(WizardFlow.sharedBlocker(state(restart: true)) == .needsRestart)
    }

    @Test("Нажатия срезаны macOS — одна общая строка про «Мониторинг ввода»")
    func keysStrippedIsShared() {
        var s = state()
        s.keysStripped = true
        #expect(WizardFlow.sharedBlocker(s) == .keysStripped)
        s.accessibilityGranted = false
        #expect(WizardFlow.sharedBlocker(s) == .noAccessibility, "доступа нет вовсе — сначала он")
        s.accessibilityGranted = true
        s.needsRestart = true
        #expect(WizardFlow.sharedBlocker(s) == .needsRestart, "доступ ещё не подхвачен — сначала перезапуск")
    }

    @Test("Сочетание стёрто — строка о сочетании раньше всего остального")
    func noShortcutFirst() {
        let s = state(mic: false, model: false, errorFixKey: false)
        for tryOut in WizardTryOut.allCases {
            #expect(WizardFlow.rowBlocker(tryOut, shortcutSet: false, s) == .noShortcut)
        }
    }

    @Test("Функция выключена (повтор из Настроек) — строка об этом раньше сочетания и ключа")
    func featureOffFirst() {
        var s = state(errorFixKey: false)
        s.switchedOff = [.errorFix]
        #expect(WizardFlow.rowBlocker(.errorFix, shortcutSet: false, s) == .featureOff)
        #expect(WizardFlow.rowBlocker(.layout, shortcutSet: true, s) == nil, "выключена только своя строка")
    }

    @Test("Опечатки без ключа — строка о ключе; пока список ключей неизвестен — молчим")
    func errorFixNeedsKey() {
        #expect(WizardFlow.rowBlocker(.errorFix, shortcutSet: true, state(errorFixKey: false)) == .noAIKey)
        #expect(WizardFlow.rowBlocker(.errorFix, shortcutSet: true,
                                      state(keysKnown: false, errorFixKey: false)) == nil)
        #expect(WizardFlow.rowBlocker(.layout, shortcutSet: true, state(errorFixKey: false)) == nil,
                "раскладке ключ не нужен")
    }

    @Test("Голос: микрофон раньше способа")
    func voiceMicrophoneFirst() {
        #expect(WizardFlow.rowBlocker(.voice, shortcutSet: true, state(mic: false, model: false)) == .noMicrophone)
        #expect(WizardFlow.rowBlocker(.voice, shortcutSet: true, state(mic: false)) == .noMicrophone)
    }

    @Test("Локальная модель: только модель, ключ не предлагается никогда")
    func localNeedsModelOnly() {
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .onDevice, model: false)) == .localModel)
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .onDevice, model: false, recognitionKey: true)) == .localModel,
                "ключ распознавания не делает локальный способ готовым")
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .onDevice, model: true, recognitionKey: false)) == nil)
    }

    @Test("Облако: только ключ, модель не нужна")
    func cloudNeedsKeyOnly() {
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudBatch, model: false, recognitionKey: true)) == nil)
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudBatch, model: true)) == .noRecognitionKey)
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudBatch, keysKnown: false)) == nil)
    }

    @Test("«Печатать на лету» — только с ключом OpenAI")
    func liveNeedsOpenAI() {
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudLive)) == .noRecognitionKey)
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudLive, recognitionKey: true)) == .liveNeedsOpenAI)
        #expect(WizardFlow.voiceMethodBlocker(state(mode: .cloudLive, recognitionKey: true, openAI: true)) == nil)
    }
}
