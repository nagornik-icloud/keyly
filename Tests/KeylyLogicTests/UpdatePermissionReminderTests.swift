import Testing
import Foundation
@testable import KeylyLogic

/// "Keyly was updated — macOS reset the permission": what the permission shade and the dead-tap
/// row key their first line on. Serialized: the reminder keeps its answer in static state.
@MainActor
@Suite(.serialized) struct UpdatePermissionReminderTests {

    /// In memory, not a suite per test: those left a plist in ~/Library/Preferences on every run
    /// (see `InMemoryDefaults`).
    private func freshDefaults() -> UserDefaults { InMemoryDefaults() }

    private func remind(ax: Bool, input: Bool) -> Bool {
        UpdatePermissionReminder.shouldRemind(
            launchedAfterUpdate: UpdatePermissionReminder.launchedAfterUpdate,
            hasAccessibility: ax, hasInputMonitoring: input)
    }

    /// Nothing recorded before → a fresh install, not an update: no reminder even without any
    /// grant (the wizard asks for them); this launch's version is stored.
    @Test func свежаяУстановкаБезНапоминания() {
        let defaults = freshDefaults()
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(UpdatePermissionReminder.previousLaunchedVersion == nil)
        #expect(!UpdatePermissionReminder.launchedAfterUpdate)
        #expect(!remind(ax: false, input: false))
        #expect(defaults.string(forKey: SettingsKeys.lastLaunchedVersion) == "3.1.0")
    }

    /// The same version as last time → an ordinary relaunch.
    @Test func таЖеВерсияНеОбновление() {
        let defaults = freshDefaults()
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(UpdatePermissionReminder.previousLaunchedVersion == "3.1.0")
        #expect(!UpdatePermissionReminder.launchedAfterUpdate)
        #expect(!remind(ax: false, input: true))
    }

    /// Another version than last time → the launch follows an update; the new version is stored,
    /// so the next launch of it is ordinary again.
    @Test func другаяВерсияОбновление() {
        let defaults = freshDefaults()
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.0.2")
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(UpdatePermissionReminder.previousLaunchedVersion == "3.0.2")
        #expect(UpdatePermissionReminder.launchedAfterUpdate)
        #expect(defaults.string(forKey: SettingsKeys.lastLaunchedVersion) == "3.1.0")

        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(!UpdatePermissionReminder.launchedAfterUpdate)
    }

    /// Updated, and both grants work → nothing to remind of.
    @Test func обновлениеСДоступомБезНапоминания() {
        let defaults = freshDefaults()
        defaults.set("3.0.2", forKey: SettingsKeys.lastLaunchedVersion)
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(UpdatePermissionReminder.launchedAfterUpdate)
        #expect(!remind(ax: true, input: true))
    }

    /// Updated, and either grant is missing → the reminder; Input Monitoring counts as much as
    /// Accessibility.
    @Test func обновлениеБезДоступаНапоминание() {
        let defaults = freshDefaults()
        defaults.set("3.0.2", forKey: SettingsKeys.lastLaunchedVersion)
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(remind(ax: false, input: true))
        #expect(remind(ax: true, input: false))
        #expect(remind(ax: false, input: false))
    }

    /// First update from a build that recorded no launches: the "What's new" version (stored as
    /// "v3.0.2 (10)") stands in. The same version there means no update.
    @Test func первоеОбновлениеПоВерсииЧтоНового() {
        let updated = freshDefaults()
        updated.set("v3.0.2 (10)", forKey: SettingsKeys.seenVersion)
        UpdatePermissionReminder.recordLaunch(defaults: updated, currentVersion: "3.1.0")
        #expect(UpdatePermissionReminder.launchedAfterUpdate)
        #expect(remind(ax: false, input: true))

        let same = freshDefaults()
        same.set("v3.1.0 (11)", forKey: SettingsKeys.seenVersion)
        UpdatePermissionReminder.recordLaunch(defaults: same, currentVersion: "3.1.0")
        #expect(!UpdatePermissionReminder.launchedAfterUpdate)
    }

    /// "What's new" closed before access is granted: closing stores the current version, and the
    /// reminder must stay for the rest of the session — decided at launch, not re-read.
    @Test func чтоНовогоЗакрытДоВыдачи() {
        let defaults = freshDefaults()
        defaults.set("v3.0.2 (10)", forKey: SettingsKeys.seenVersion)
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        defaults.set("v3.1.0 (11)", forKey: SettingsKeys.seenVersion)   // the card is closed
        #expect(remind(ax: false, input: true))

        // Granted and restarted: the next launch is an ordinary one.
        UpdatePermissionReminder.recordLaunch(defaults: defaults, currentVersion: "3.1.0")
        #expect(!remind(ax: false, input: true))
    }

    /// The recorded launch outranks "What's new": a stale seen version does not fake an update.
    @Test func записанныйЗапускВажнееЧтоНового() {
        #expect(!UpdatePermissionReminder.isUpdate(previousLaunched: "3.1.0", seenVersion: "v3.0.2 (10)",
                                                   currentVersion: "3.1.0"))
        #expect(!UpdatePermissionReminder.isUpdate(previousLaunched: nil, seenVersion: "", currentVersion: "3.1.0"))
        #expect(!UpdatePermissionReminder.isUpdate(previousLaunched: "3.0.2", seenVersion: nil, currentVersion: ""))
    }
}
