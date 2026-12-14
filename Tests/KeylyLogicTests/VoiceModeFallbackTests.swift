import Foundation
import Testing
@testable import KeylyLogic

/// The recognition method switches by itself only away from a method that really doesn't work
/// and only toward one that really does. Everything else — unknown keys, no network, a model
/// that is downloading — must leave the person's setting alone.
@Suite("VoiceModeFallback — недоступный способ переключается сам")
struct VoiceModeFallbackTests {

    /// Everything works: OpenAI key, the local model on disk.
    private static let all = VoiceModeAvailability(
        keysKnown: true, hasRecognitionKey: true, recognitionKeyIsOpenAI: true, localModel: .usable)

    private func with(_ change: (inout VoiceModeAvailability) -> Void) -> VoiceModeAvailability {
        var a = Self.all
        change(&a)
        return a
    }

    private func decide(_ current: VoiceRecognitionMode, chosen: VoiceRecognitionMode? = nil,
                        _ a: VoiceModeAvailability) -> VoiceModeFallback.Decision {
        VoiceModeFallback.decide(current: current, chosen: chosen ?? current, availability: a)
    }

    // MARK: - Nothing to do

    @Test("Всё работает — ничего не трогаем", arguments: VoiceRecognitionMode.allCases)
    func workingMethodStays(mode: VoiceRecognitionMode) {
        #expect(decide(mode, Self.all) == .keep)
    }

    @Test("Ключи неизвестны (демо, QA, отказ Связки) — ничего, даже если ключей «нет»",
          arguments: VoiceRecognitionMode.allCases)
    func unknownKeysChangeNothing(mode: VoiceRecognitionMode) {
        let unknown = VoiceModeAvailability(keysKnown: false, hasRecognitionKey: false,
                                            recognitionKeyIsOpenAI: false, localModel: .missing)
        #expect(decide(mode, unknown) == .keep)
        // Nor a return to the remembered choice: the list it would be judged by is not real.
        #expect(decide(.onDevice, chosen: .cloudBatch, with { $0.keysKnown = false }) == .keep)
    }

    @Test("Нет сети — не недоступность: во входах её нет вовсе, облачный способ с ключом остаётся")
    func noNetworkIsNotUnavailability() {
        // Offline is refused before recording (`refusalBeforeRecording`) and passes by itself; a
        // switch would outlive it and move the person off their method for a passing state.
        #expect(decide(.cloudBatch, Self.all) == .keep)
        #expect(decide(.cloudLive, Self.all) == .keep)
    }

    @Test("Локальная модель качается или упала — локальный способ НЕ бросаем",
          arguments: [VoiceModeAvailability.LocalModel.unsettled, .missing])
    func localIsNotLeftByDefault(local: VoiceModeAvailability.LocalModel) {
        #expect(decide(.onDevice, with { $0.localModel = local }) == .keep)
    }

    // MARK: - Switching

    @Test("«Вставить целиком» без ключа → локальная, если модель на месте")
    func batchWithoutKeyGoesLocal() {
        let a = with { $0.hasRecognitionKey = false; $0.recognitionKeyIsOpenAI = false }
        #expect(decide(.cloudBatch, a) == .switchTo(.onDevice, because: .noRecognitionKey))
    }

    @Test("«Печать на лету» с ключом Gemini → «Вставить целиком»")
    func liveWithGeminiGoesBatch() {
        #expect(decide(.cloudLive, with { $0.recognitionKeyIsOpenAI = false })
                == .switchTo(.cloudBatch, because: .liveNeedsOpenAI))
    }

    /// The stored recognition model is the FILE model; live typing streams with its own
    /// (`RecognitionModelPlan`). A stored `whisper-1` used to switch live typing off — the
    /// availability no longer even carries the model, so it can't.
    @Test("Запись старой версии «модель не печатает на лету» читается и ведёт обратно к печати на лету")
    func legacyLiveModelNoteLeadsBack() throws {
        let old = VoiceModeSwitchNote(kind: .switched, from: .cloudLive, to: .cloudBatch,
                                      reason: .liveModelCantStream, date: Date(timeIntervalSince1970: 1_765_000_000))
        let decoded = try JSONDecoder().decode(VoiceModeSwitchNote.self, from: JSONEncoder().encode(old))
        let chosen = VoiceModeFallback.chosen(stored: .cloudLive, current: .cloudBatch,
                                              lastSwitchTarget: decoded.to)
        #expect(chosen == .cloudLive)
        #expect(decide(.cloudBatch, chosen: chosen, Self.all) == .restore(.cloudLive))
    }

    @Test("«Печать на лету» без ключа совсем → мимо облака сразу в локальную")
    func liveWithoutKeyGoesLocal() {
        let a = with { $0.hasRecognitionKey = false; $0.recognitionKeyIsOpenAI = false }
        #expect(decide(.cloudLive, a) == .switchTo(.onDevice, because: .noRecognitionKey))
    }

    // MARK: - Nowhere to go

    @Test("Цель недоступна (модели нет, качается или упала) — не переключаем: «застряли»",
          arguments: [VoiceModeAvailability.LocalModel.missing, .unsettled])
    func unavailableTargetIsNoSwitch(local: VoiceModeAvailability.LocalModel) {
        let a = with { $0.hasRecognitionKey = false; $0.recognitionKeyIsOpenAI = false; $0.localModel = local }
        #expect(decide(.cloudBatch, a) == .stuck)
        #expect(decide(.cloudLive, a) == .stuck)
    }

    // MARK: - Coming back

    @Test("Выбранный человеком способ снова работает (заменил ключ) — возвращаем его")
    func chosenComesBack() {
        #expect(decide(.onDevice, chosen: .cloudBatch, Self.all) == .restore(.cloudBatch))
        #expect(decide(.cloudBatch, chosen: .cloudLive, Self.all) == .restore(.cloudLive))
    }

    @Test("Выбранный ещё не работает — остаёмся на запасном, без новых переключений")
    func chosenStillBrokenStaysOnFallback() {
        // Live chosen, the key is Gemini now: batch is the working fallback, nothing to do.
        #expect(decide(.cloudBatch, chosen: .cloudLive, with { $0.recognitionKeyIsOpenAI = false }) == .keep)
    }

    @Test("Запасной тоже сломался — уходим дальше, выбор человека не забываем")
    func fallbackBreaksToo() {
        let a = with { $0.hasRecognitionKey = false; $0.recognitionKeyIsOpenAI = false }
        #expect(decide(.cloudBatch, chosen: .cloudLive, a) == .switchTo(.onDevice, because: .noRecognitionKey))
    }

    // MARK: - The person's choice

    @Test("Выбора не помним (старая установка) — выбор = текущий способ")
    func noStoredChoiceMeansCurrent() {
        #expect(VoiceModeFallback.chosen(stored: nil, current: .cloudBatch, lastSwitchTarget: nil) == .cloudBatch)
    }

    @Test("Способ отличается от выбора, потому что переключили МЫ, — выбор стоит")
    func ourSwitchKeepsTheChoice() {
        #expect(VoiceModeFallback.chosen(stored: .cloudBatch, current: .onDevice,
                                         lastSwitchTarget: .onDevice) == .cloudBatch)
    }

    @Test("Способ сменил кто-то другой (импорт настроек) — это и есть новый выбор")
    func outsideChangeIsTheNewChoice() {
        #expect(VoiceModeFallback.chosen(stored: .cloudBatch, current: .cloudLive,
                                         lastSwitchTarget: .onDevice) == .cloudLive)
        #expect(VoiceModeFallback.chosen(stored: .cloudBatch, current: .onDevice,
                                         lastSwitchTarget: nil) == .onDevice)
    }

    // MARK: - The one switch point

    @Test("Локальная модель не уходит в облако НИКОГДА — ни без модели, ни с рабочим облаком")
    func localIsNeverLeftForCloud() {
        // Every local state, with a working cloud key and without: the press downloads the model
        // instead, the method stays.
        for local in [VoiceModeAvailability.LocalModel.missing, .unsettled, .usable] {
            #expect(decide(.onDevice, with { $0.localModel = local }) == .keep)
            let noCloud = with { $0.localModel = local; $0.hasRecognitionKey = false; $0.recognitionKeyIsOpenAI = false }
            #expect(decide(.onDevice, noCloud) == .keep)
        }
        // The model arriving still brings a chosen local method back from the cloud.
        #expect(decide(.cloudBatch, chosen: .onDevice, Self.all) == .restore(.onDevice))
    }

    // MARK: - No ping-pong

    /// Every input combination: after applying a decision, the next decision is "keep" (or the
    /// same "stuck"). Otherwise the observer, which reacts to its own write, would flip the
    /// method back and forth.
    @Test("После любого решения следующее — «ничего»: нет качелей")
    func decisionsSettle() {
        let locals: [VoiceModeAvailability.LocalModel] = [.usable, .missing, .unsettled]
        for hasKey in [false, true] {
            for isOpenAI in [false, true] where hasKey || !isOpenAI {
                for local in locals {
                    let a = VoiceModeAvailability(keysKnown: true, hasRecognitionKey: hasKey,
                                                  recognitionKeyIsOpenAI: isOpenAI, localModel: local)
                    for current in VoiceRecognitionMode.allCases {
                        for chosen in VoiceRecognitionMode.allCases {
                            var mode = current
                            var first = VoiceModeFallback.decide(current: mode, chosen: chosen,
                                                                 availability: a)
                            switch first {
                            case .switchTo(let target, _), .restore(let target): mode = target
                            case .keep, .stuck: first = .keep
                            }
                            let second = VoiceModeFallback.decide(current: mode, chosen: chosen,
                                                                  availability: a)
                            #expect(second == .keep || second == .stuck,
                                    "\(current)→\(mode) chosen \(chosen) \(a): \(second)")
                            // A switch never lands on a method that doesn't work.
                            if case .switchTo(let target, _) = first {
                                #expect(VoiceModeFallback.works(target, a))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - The note survives a restart

    @Test("Запись о переключении переживает перезапуск: кодируется и читается обратно")
    func noteRoundTrips() throws {
        let note = VoiceModeSwitchNote(kind: .switched, from: .cloudLive, to: .cloudBatch,
                                       reason: .liveNeedsOpenAI, date: Date(timeIntervalSince1970: 1_765_000_000))
        let decoded = try JSONDecoder().decode(VoiceModeSwitchNote.self, from: JSONEncoder().encode(note))
        #expect(decoded == note)
    }
}
