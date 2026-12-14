import SwiftUI
import CoreGraphics

/// The shade over the main window while Accessibility is missing: without it no feature works at
/// all. The window decides WHEN to show it (`hasAccessibilityAccess`); this view is what it shows.
///
/// A view of its own, not a piece of `OnboardingView`, so its wording can change without touching
/// the window's file.
struct AccessibilityVeilView: View {
    /// The launch follows an update and a grant is missing: the card names that cause first.
    var afterUpdate: Bool = UpdatePermissionReminder.remindsNow
    /// "Allow": System Settings → Accessibility, plus the system prompt.
    let onAllow: () -> Void

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()
                .blur(radius: 2)
                .overlay(Color.black.opacity(0.25))
                .allowsHitTesting(true)

            card(
                icon: "lock.shield",
                title: "permission.ax.title".loc,
                lead: afterUpdate ? "permission.ax.afterUpdate".loc : nil,
                // The retick paragraph is for the person whose Keyly is ALREADY ticked: after an
                // app update macOS keeps the tick but stops honoring it. Right after an update it
                // IS the fix, so it comes before the general paragraph.
                message: afterUpdate
                    ? "permission.ax.retick".loc + "\n\n" + "permission.ax.message".loc
                    : "permission.ax.message".loc + "\n\n" + "permission.ax.retick".loc,
                tint: Theme.Colors.danger,
                action: onAllow
            )
        }
    }

    private func card(icon: String, title: String, lead: String?, message: String, tint: Color,
                      action: @escaping () -> Void) -> some View {
        VStack(spacing: Theme.Space.l) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(Theme.Typography.title(17))
                .foregroundStyle(Theme.Colors.fg)
            VStack(spacing: Theme.Space.s) {
                if let lead {
                    Text(lead)
                        .font(Theme.Typography.bodyEmphasis)
                        .foregroundStyle(Theme.Colors.fg)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("keyly.veil.afterUpdate")
                }
                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .frame(maxWidth: 380)
            Button("common.allow".loc, action: action)
                .buttonStyle(KeylyPrimaryButtonStyle())
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 460)
        .background(Theme.Colors.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1)
        )
    }
}

extension UpdatePermissionReminder {
    /// The reminder for the window right now: the recorded launch plus both grants read live.
    /// Kept out of `UpdatePermissionReminder.swift`, whose test package links no system frameworks.
    static var remindsNow: Bool {
        shouldRemind(launchedAfterUpdate: launchedAfterUpdate,
                     hasAccessibility: AccessibilityPermission.isTrusted,
                     hasInputMonitoring: CGPreflightListenEventAccess())
    }
}
