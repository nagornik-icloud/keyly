import CoreServices
import Testing
@testable import KeylyLogic

/// The launch window fails SILENTLY in both directions: a window every morning at login (people
/// switch autostart off to get rid of it), or no window at all where the person needs to see why
/// nothing works.
struct LaunchKindTests {

    private let openApp = AEEventID(kAEOpenApplication)
    private let loginItem = OSType(keyAELaunchedAsLogInItem)

    @Test("Пометка входа в систему в событии запуска — это автозапуск")
    func loginItemMarkIsAtLogin() {
        #expect(LaunchKind.resolve(eventID: openApp, launchProperty: loginItem, parentBundleID: nil) == .atLogin)
    }

    @Test("Обычный запуск без пометки — ручной")
    func plainLaunchIsManual() {
        #expect(LaunchKind.resolve(eventID: openApp, launchProperty: nil, parentBundleID: nil) == .manual)
        #expect(LaunchKind.resolve(eventID: nil, launchProperty: nil, parentBundleID: nil) == .manual)
        // Another property on the same event (e.g. a restored app) is not a login item by itself.
        #expect(LaunchKind.resolve(eventID: openApp, launchProperty: OSType(0x7273_746F), parentBundleID: nil) == .manual)
    }

    @Test("Пометка входа учитывается только у события открытия приложения")
    func loginMarkOnlyOnOpenApplication() {
        let openDocuments = AEEventID(kAEOpenDocuments)
        #expect(LaunchKind.resolve(eventID: openDocuments, launchProperty: loginItem, parentBundleID: nil) == .manual)
    }

    @Test("Запущено окном входа в систему — автозапуск, даже без пометки в событии")
    func loginWindowParentIsAtLogin() {
        #expect(LaunchKind.resolve(eventID: nil, launchProperty: nil,
                                   parentBundleID: "com.apple.loginwindow") == .atLogin)
        #expect(LaunchKind.resolve(eventID: openApp, launchProperty: nil,
                                   parentBundleID: "com.apple.finder") == .manual)
    }

    // MARK: - Which window opens

    @Test("Мастер не пройден — мастер при любом запуске, в том числе при автозапуске")
    func wizardUntilFinished() {
        for kind in [LaunchKind.manual, .atLogin] {
            for ax in [true, false] {
                #expect(LaunchWindow.choose(kind: kind, wizardCompleted: false, accessibilityGranted: ax) == .wizard)
            }
        }
    }

    @Test("Ручной запуск после мастера открывает окно")
    func manualLaunchOpensMainWindow() {
        #expect(LaunchWindow.choose(kind: .manual, wizardCompleted: true, accessibilityGranted: true) == .main)
        #expect(LaunchWindow.choose(kind: .manual, wizardCompleted: true, accessibilityGranted: false) == .main)
    }

    @Test("Автозапуск после мастера окно не открывает")
    func loginLaunchStaysQuiet() {
        #expect(LaunchWindow.choose(kind: .atLogin, wizardCompleted: true, accessibilityGranted: true) == .none)
    }

    @Test("Автозапуск без Универсального доступа открывает окно — иначе хоткеи молчат без объяснения")
    func loginLaunchWithoutAccessibilityExplains() {
        #expect(LaunchWindow.choose(kind: .atLogin, wizardCompleted: true, accessibilityGranted: false) == .main)
    }
}
