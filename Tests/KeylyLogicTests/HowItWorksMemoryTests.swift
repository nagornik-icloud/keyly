import Testing
import Foundation
@testable import KeylyLogic

/// "How it works": expanded on the first visit to a screen, collapsed after — per screen.
@Suite struct HowItWorksMemoryTests {

    /// In memory: a suite per test left a plist in ~/Library/Preferences on every run.
    private func freshDefaults() -> UserDefaults { InMemoryDefaults() }

    /// Never opened → expanded.
    @Test func первыйЗаходРаскрыт() {
        let memory = HowItWorksMemory(defaults: freshDefaults())
        #expect(memory.isFirstVisit("layoutSwitch"))
    }

    /// Shown once → the next visit opens collapsed.
    @Test func послеПоказаСвёрнут() {
        let memory = HowItWorksMemory(defaults: freshDefaults())
        memory.markShown("layoutSwitch")
        #expect(!memory.isFirstVisit("layoutSwitch"))
    }

    /// Remembered PER SCREEN: having read the tips on one screen does not hide them on another.
    @Test func помнитсяПоЭкрану() {
        let memory = HowItWorksMemory(defaults: freshDefaults())
        memory.markShown("layoutSwitch")
        #expect(memory.isFirstVisit("errorFix"))
        memory.markShown("errorFix")
        #expect(!memory.isFirstVisit("layoutSwitch"))
        #expect(!memory.isFirstVisit("errorFix"))
    }

    /// Marking twice keeps one entry: the list does not grow with every visit.
    @Test func повторнаяОтметкаНеКопится() {
        let defaults = freshDefaults()
        let memory = HowItWorksMemory(defaults: defaults)
        memory.markShown("voiceToText")
        memory.markShown("voiceToText")
        #expect(defaults.stringArray(forKey: HowItWorksMemory.defaultsKey) == ["voiceToText"])
    }

    /// Survives a relaunch: a new memory over the same defaults sees the old marks.
    @Test func переживаетПерезапуск() {
        let defaults = freshDefaults()
        HowItWorksMemory(defaults: defaults).markShown("appLauncher")
        #expect(!HowItWorksMemory(defaults: defaults).isFirstVisit("appLauncher"))
    }
}
