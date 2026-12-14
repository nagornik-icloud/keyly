import SwiftUI

/// Step 1 "Access": in a few lines what Keyly does — including the two things a newcomer gets
/// wrong (any action fits a single key, even F5; the layout changes only on the shortcut,
/// never by itself) — then the two permissions.
struct WizardAccessStep: View {
    let accessibilityGranted: Bool
    /// Accessibility shows as granted, but the event tap fails to start until a restart.
    let needsRestart: Bool
    /// Accessibility works, but macOS strips key presses from the tap (Input Monitoring): the card
    /// names that list and opens it instead of saying "Granted".
    var keysStripped: Bool = false
    @Binding var microphoneGranted: Bool
    /// macOS has not asked about the microphone yet — the button says "Allow", not "Open Settings".
    @Binding var microphoneCanAsk: Bool
    /// The locked "Next" was pressed: only then the reason line shows. Hanging from the moment the
    /// step opened, it was the brightest thing on a screen where nothing had gone wrong yet — "as
    /// if I had already made a mistake".
    let showsBlockedReason: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("wizard.hello.title".loc)
                    .font(Theme.Typography.title(20))
                    .foregroundStyle(Theme.Colors.fg)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    introLine("text.cursor", "wizard.access.what".loc)
                    introLine("keyboard", "wizard.access.singleKey".loc)
                    // The same sentence as on the website: someone used to Punto Switcher waits
                    // for the layout to change by itself and decides Keyly is broken.
                    introLine("globe", "wizard.access.layoutOnShortcut".loc)
                }
            }
            // One group at 12pt: the two cards and the reason line belong together.
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("wizard.permissions.title".loc)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                // Launch asks for nothing, so THESE buttons are the first request. The
                // Accessibility request comes first in the same press: until it, Keyly is not in the
                // Accessibility list at all, and the opened pane would have nothing to tick.
                // Granted but not applied until a restart (macOS does not pick up Accessibility on
                // the fly if it was PREVIOUSLY denied): the card itself says so and holds "Restart".
                // Key presses stripped (Input Monitoring): the card says what is wrong, not
                // "Accessibility" over a text about another list, and holds both steps of the fix,
                // as on Overview and step 3 — the hint ends with "restart Keyly".
                if accessibilityGranted && !needsRestart && keysStripped {
                    permissionRow(granted: false,
                                  warns: true,
                                  alsoRestart: true,
                                  title: "overview.check.deadTap".loc,
                                  why: "overview.check.deadTap.hint.inputMonitoring".loc,
                                  button: "common.open".loc,
                                  id: "keyly.wizard.access.inputMonitoring") {
                        AccessibilityPermission.openInputMonitoringSettings()
                    }
                } else {
                    permissionRow(granted: accessibilityGranted,
                                  needsRestart: needsRestart,
                                  title: "wizard.permissions.accessibility".loc,
                                  why: "wizard.permissions.accessibility.why".loc,
                                  button: "wizard.permissions.open".loc,
                                  id: "keyly.wizard.access.accessibility") {
                        _ = AccessibilityPermission.ensurePermission(prompt: true)
                        AccessibilityPermission.openAccessibilitySettings()
                    }
                }
                // Not asked yet — "Allow" shows the system dialog and nothing else; after a refusal
                // macOS won't ask again, so the button becomes "Open Settings" (`ensurePermission`
                // opens the Microphone pane).
                permissionRow(granted: microphoneGranted,
                              title: "wizard.permissions.microphone".loc,
                              why: "wizard.permissions.microphone.why".loc,
                              button: (microphoneCanAsk ? "common.allow" : "wizard.permissions.open").loc,
                              id: "keyly.wizard.access.microphone") {
                    MicrophonePermission.ensurePermission(prompt: true) { granted in
                        microphoneGranted = granted
                        microphoneCanAsk = MicrophonePermission.canAsk
                    }
                }

                if showsBlockedReason {
                    // Explain WHY the button is unavailable: a disabled button with no reason
                    // reads as broken. Shown in answer to a press on it, not in advance.
                    Text("wizard.permissions.blocked".loc)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.warning)
                }
            }
        }
    }

    private func introLine(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.fgMuted)
                .frame(width: 20)
            Text(text)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.fg)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func permissionRow(granted: Bool, needsRestart: Bool = false, warns: Bool = false,
                               alsoRestart: Bool = false, title: String, why: String,
                               button: String, id: String, action: @escaping () -> Void) -> some View {
        // Two rows in one: the status icon sits on the title's line (inner, by baseline), the
        // button is centered on the whole text block (outer). A flexible card split the step's
        // free height and shrank once granted — so the card hugs its content.
        Group {
            if alsoRestart {
                // Two ways out ("Open", "Restart") beside the text squeezed the Russian hint into a
                // five-line column; under the text, aligned with it, the hint keeps the card's width.
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    permissionLabel(granted: granted, warns: needsRestart || warns, title: title,
                                    text: why)
                    HStack(spacing: Theme.Space.s) {
                        Button(button, action: action)
                            .buttonStyle(KeylySecondaryButtonStyle())
                            .accessibilityIdentifier(id)
                        Button("wizard.permissions.restart".loc) { PermissionStaleness.relaunch() }
                            .buttonStyle(KeylySecondaryButtonStyle())
                            .accessibilityIdentifier("keyly.wizard.access.restartAfterInputMonitoring")
                    }
                    .padding(.leading, Self.iconWidth + Theme.Space.m)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: Theme.Space.m) {
                    permissionLabel(granted: granted, warns: needsRestart || warns, title: title,
                                    text: needsRestart ? "wizard.permissions.needsRestart".loc : why)
                    Spacer(minLength: Theme.Space.m)
                    permissionAction(granted: granted, needsRestart: needsRestart, button: button,
                                     id: id, action: action)
                }
            }
        }
        .padding(Theme.Space.m)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                        .stroke(Theme.Colors.border, lineWidth: 1)
                )
        )
    }

    private static let iconWidth: CGFloat = 20

    private func permissionLabel(granted: Bool, warns: Bool, title: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            // A lock, not an empty circle: the circle read as a radio button, as if one of the
            // two had to be picked.
            statusIcon(granted: granted, warns: warns)
                .font(.system(size: 14))
                .frame(width: Self.iconWidth)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                Text(text)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Lock until granted, a green check once it works, a warning while it waits for a restart.
    @ViewBuilder
    private func statusIcon(granted: Bool, warns: Bool) -> some View {
        if warns {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.Colors.warning)
        } else if granted {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Colors.success)
        } else {
            Image(systemName: "lock").foregroundStyle(Theme.Colors.fgDim)
        }
    }

    /// The button, or "Granted" in its place, in a slot of ONE width — the widest label the slot
    /// can show. When the button simply disappeared, the description re-wrapped into the freed
    /// width, the card changed height, and the card below jumped right as the person came back
    /// from System Settings.
    private func permissionAction(granted: Bool, needsRestart: Bool, button: String,
                                  id: String, action: @escaping () -> Void) -> some View {
        ZStack(alignment: .trailing) {
            Group {
                Button("wizard.permissions.open".loc) {}
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("common.allow".loc) {}
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("wizard.permissions.restart".loc) {}
                    .buttonStyle(KeylyPrimaryButtonStyle())
            }
            .hidden()
            .accessibilityHidden(true)
            if needsRestart {
                // The step's one primary action while the access waits for a restart.
                Button("wizard.permissions.restart".loc) { PermissionStaleness.relaunch() }
                    .buttonStyle(KeylyPrimaryButtonStyle())
                    .accessibilityIdentifier(id)
            } else if granted {
                Text("wizard.permissions.granted".loc)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.success)
                    .accessibilityIdentifier(id)
            } else {
                Button(button, action: action)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .accessibilityIdentifier(id)
            }
        }
    }
}
