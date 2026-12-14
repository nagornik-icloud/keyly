import CoreServices
import Foundation

/// How macOS started the process — decides whether Keyly may open a window on its own.
///
/// A login item starts silently: Keyly is a background utility, and a window in the middle of
/// the screen after every login is a chore people get rid of by switching autostart off —
/// after which the product "stops existing".
enum LaunchKind: Equatable {
    /// Opened by a person (Finder, Spotlight, Dock, `open`), including the relaunch after
    /// re-granting a permission.
    case manual
    /// Opened by macOS at login.
    case atLogin

    static let loginWindowBundleID = "com.apple.loginwindow"

    /// - Parameters:
    ///   - eventID / launchProperty: the open-application Apple Event the launch is handling and
    ///     its `keyAEPropData`. macOS marks a login-item launch — including one registered with
    ///     `SMAppService.mainApp`, which is how Keyly registers — with `keyAELaunchedAsLogInItem`.
    ///   - parentBundleID: the parent process. A fallback for login items that loginwindow starts
    ///     itself: a person never launches an app with loginwindow as its parent.
    static func resolve(eventID: AEEventID?, launchProperty: OSType?, parentBundleID: String?) -> LaunchKind {
        if eventID == AEEventID(kAEOpenApplication),
           launchProperty == OSType(keyAELaunchedAsLogInItem) {
            return .atLogin
        }
        return parentBundleID == loginWindowBundleID ? .atLogin : .manual
    }
}

/// Which window Keyly opens when it starts.
enum LaunchWindow: Equatable {
    case wizard
    case main
    case none

    /// - The wizard opens on any launch until it is finished: closed halfway, it comes back.
    /// - A manual launch opens the main window — the person launched the app to see it.
    /// - At login the window stays closed, UNLESS Accessibility is missing. Launch no longer asks
    ///   for permissions, and without Accessibility the event tap is not started, so the alarm
    ///   icon never lights: a silent window-less start would leave every hotkey dead with nothing
    ///   on screen saying why. The window's permission shade is that explanation.
    static func choose(kind: LaunchKind, wizardCompleted: Bool, accessibilityGranted: Bool) -> LaunchWindow {
        guard wizardCompleted else { return .wizard }
        switch kind {
        case .manual:  return .main
        case .atLogin: return accessibilityGranted ? .none : .main
        }
    }
}
