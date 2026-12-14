import Foundation

/// The Settings switch "Text field in Chrome, Slack, Figma" (Settings → Advanced).
///
/// On — layout switch and typo fix see the field in Chromium browsers and Electron apps, at the
/// price of those apps running in accessibility mode (`AXTreeWaker`, `AXWakeLedger`). Off — the
/// flags Keyly set are cleared, and the field check works there without the tree (typing echo).
/// On by default: that is how the field check worked before the switch existed.
enum AXTreeWakeSetting {

    /// Posted on change; `AXTreeWaker` clears or sets the flags right away.
    static let changed = Notification.Name("axTreeWakeChanged")

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKeys.wakeAccessibilityTree) as? Bool ?? true }
        set {
            guard newValue != isEnabled else { return }
            UserDefaults.standard.set(newValue, forKey: SettingsKeys.wakeAccessibilityTree)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }
}
