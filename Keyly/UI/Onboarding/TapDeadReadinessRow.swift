import SwiftUI

/// The Overview "Readiness" row "Key presses are not arriving": the key tap is dead.
///
/// The usual case is right after an update: the grant belongs to the old build, so the
/// Accessibility list shows Keyly ALREADY ticked, and "Open" alone led to a screen where
/// everything looks fine. The row says the two steps that actually help — untick and tick again,
/// then restart (macOS picks the grant up only at launch) — and gives the restart right here, the
/// same one the wizard uses.
///
/// A second cause has its own wording: the tap is alive but macOS strips key presses from it
/// because Keyly's Input Monitoring entry is off or belongs to an older build (`EventTapGrant`).
/// Ticking Accessibility again does nothing there, so the row names Input Monitoring and opens it.
///
/// A view of its own, not a piece of the Overview screen, so its wording can change without
/// touching the Overview's file. Overview decides WHEN to show it.
struct TapDeadReadinessRow: View {
    /// The launch follows an update and a grant is missing: the hint names that cause first, then
    /// the same two steps.
    var afterUpdate: Bool = UpdatePermissionReminder.remindsNow
    /// The tap is enabled but receives no key presses: Input Monitoring is what to fix.
    var keysStripped: Bool = HotKeyManager.shared.keysStrippedBySystem
    /// Overrides what "Open" does (the QA catalog passes a no-op). By default it opens the list the
    /// hint names.
    var onOpen: (() -> Void)? = nil
    var onRestart: () -> Void = { PermissionStaleness.relaunch() }

    private var hintKey: String {
        if keysStripped { return "overview.check.deadTap.hint.inputMonitoring" }
        return afterUpdate ? "overview.check.deadTap.hint.afterUpdate" : "overview.check.deadTap.hint"
    }

    var body: some View {
        ReadinessRowView(icon: "exclamationmark.triangle", title: "overview.check.deadTap".loc,
                         hint: hintKey.loc,
                         action: "common.open".loc,
                         secondaryAction: "wizard.permissions.restart".loc,
                         performSecondary: onRestart,
                         perform: onOpen ?? { [keysStripped] in
                             if keysStripped {
                                 AccessibilityPermission.openInputMonitoringSettings()
                             } else {
                                 AccessibilityPermission.openAccessibilitySettings()
                             }
                         })
    }
}
