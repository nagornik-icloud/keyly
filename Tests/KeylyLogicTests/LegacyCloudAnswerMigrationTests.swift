import Foundation
import Testing
@testable import KeylyLogic

/// The old "download or recognise in the cloud?" answer stops acting; the method stays as chosen.
/// A local pick never sends anything to the cloud.
@Suite("LegacyCloudAnswerMigration — старый ответ «облако» стирается, способ не меняется")
struct LegacyCloudAnswerMigrationTests {

    /// Settings in memory per test: the real domain is never touched, and nothing is left in
    /// ~/Library/Preferences (`InMemoryDefaults`).
    private func makeDefaults() -> UserDefaults { InMemoryDefaults() }

    @Test("Ответ «облако» при локальном способе: ответ стёрт, способ остался локальным")
    func cloudAnswerErasedModeKept() {
        let defaults = makeDefaults()
        defaults.set("useCloud", forKey: LegacyCloudAnswerMigration.storageKey)
        defaults.set(VoiceRecognitionMode.onDevice.rawValue, forKey: SettingsKeys.voiceRecognitionMode)

        #expect(LegacyCloudAnswerMigration.run(defaults: defaults) == "useCloud")

        #expect(defaults.object(forKey: LegacyCloudAnswerMigration.storageKey) == nil)
        #expect(defaults.string(forKey: SettingsKeys.voiceRecognitionMode) == VoiceRecognitionMode.onDevice.rawValue)
        #expect(defaults.object(forKey: SettingsKeys.voiceModeSwitchNote) == nil, "никакой строки о переключении")
    }

    @Test("Способ не сохранён (по умолчанию): ответ стёрт, способ так и не записан — остаётся по умолчанию")
    func defaultModeStaysDefault() {
        let defaults = makeDefaults()
        defaults.set("useCloud", forKey: LegacyCloudAnswerMigration.storageKey)

        LegacyCloudAnswerMigration.run(defaults: defaults)

        #expect(defaults.object(forKey: LegacyCloudAnswerMigration.storageKey) == nil)
        #expect(defaults.object(forKey: SettingsKeys.voiceRecognitionMode) == nil)
    }

    @Test("Ответ «скачать» и облачный способ: ответ стёрт, облачный способ не тронут")
    func otherAnswersAndModes() {
        let defaults = makeDefaults()
        defaults.set("download", forKey: LegacyCloudAnswerMigration.storageKey)
        defaults.set(VoiceRecognitionMode.cloudLive.rawValue, forKey: SettingsKeys.voiceRecognitionMode)

        #expect(LegacyCloudAnswerMigration.run(defaults: defaults) == "download")
        #expect(defaults.object(forKey: LegacyCloudAnswerMigration.storageKey) == nil)
        #expect(defaults.string(forKey: SettingsKeys.voiceRecognitionMode) == VoiceRecognitionMode.cloudLive.rawValue)
    }

    @Test("Нечего стирать — ничего не делает (каждый запуск)")
    func nothingToErase() {
        let defaults = makeDefaults()
        #expect(LegacyCloudAnswerMigration.run(defaults: defaults) == nil)
        #expect(defaults.dictionaryRepresentation().keys.contains(LegacyCloudAnswerMigration.storageKey) == false)
    }
}
