import SwiftUI

/// Step 3 "Keys": the three main shortcuts, and each one is tried right here. The field beside a shortcut is a plain text field
/// of this window: the real shortcut works in it — the guide's window counts as a text field once
/// a field in it has focus (`CaretProbe`, branch `own_app`).
///
/// Under each row stands either the try-out's instruction or the ONE thing in its way:
/// a field where the press silently does nothing would read as a broken product.
struct WizardKeysStep: View {
    let state: WizardTryOutState
    let context: WizardNoticeContext
    /// QA capture: fields drawn as text (`ImageRenderer` doesn't capture live ones).
    let snapshot: Bool

    @State private var layoutText = ""
    @State private var errorFixText = ""
    @State private var voiceText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 6) {
                Text("wizard.keys.title".loc)
                    .font(Theme.Typography.title(20))
                    .foregroundStyle(Theme.Colors.fg)
                // Without Accessibility no row can work: said once here, in the subtitle's place,
                // instead of the same line under each of the three rows.
                if let shared = WizardFlow.sharedBlocker(state) {
                    WizardBlockerNotice(blocker: shared, context: context)
                } else {
                    Text("wizard.keys.subtitle".loc)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            WizardHotkeyRows(snapshot: snapshot) { tryOut in
                tryOutField(tryOut)
            } note: { tryOut, combo in
                note(tryOut, combo: combo)
            }
        }
    }

    @ViewBuilder
    private func note(_ tryOut: WizardTryOut, combo: KeyCombo?) -> some View {
        if let blocker = WizardFlow.rowBlocker(tryOut, shortcutSet: combo != nil, state) {
            WizardBlockerNotice(blocker: blocker, context: context)
        } else {
            // The instruction is the line a newcomer acts on: primary text, not a grey caption.
            WizardNotice(icon: "hand.point.up.left", title: instruction(tryOut), quiet: true)
        }
    }

    private func instruction(_ tryOut: WizardTryOut) -> String {
        switch tryOut {
        case .layout:   return "wizard.keys.layout.tryIt".loc
        case .errorFix: return "wizard.keys.errorFix.tryIt".loc
        // The guide's one place that says how to dictate — press, speak, press again.
        case .voice:    return "wizard.keys.voice.tryIt".loc
        }
    }

    @ViewBuilder
    private func tryOutField(_ tryOut: WizardTryOut) -> some View {
        let placeholder = placeholder(tryOut)
        Group {
            if snapshot {
                Text(placeholder)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .keylyFieldBox()
            } else {
                TextField(keylyPlaceholder: placeholder, text: text(tryOut))
                    .textFieldStyle(KeylyTextFieldStyle())
            }
        }
        .font(Theme.Typography.body)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("wizard.keys.tryOut.a11y".loc(title(tryOut)))
        .accessibilityIdentifier("keyly.wizard.keys.\(axKey(tryOut)).tryOut")
    }

    private func placeholder(_ tryOut: WizardTryOut) -> String {
        switch tryOut {
        case .layout:   return "module.tryOut.layout.placeholder".loc
        case .errorFix: return "module.tryOut.errorFix.placeholder".loc
        case .voice:    return "wizard.keys.voice.placeholder".loc
        }
    }

    private func title(_ tryOut: WizardTryOut) -> String {
        switch tryOut {
        case .layout:   return "wizard.hotkeys.layout".loc
        case .errorFix: return "wizard.hotkeys.errorFix".loc
        case .voice:    return "wizard.hotkeys.voice".loc
        }
    }

    private func axKey(_ tryOut: WizardTryOut) -> String {
        switch tryOut {
        case .layout:   return "layout"
        case .errorFix: return "errorFix"
        case .voice:    return "voice"
        }
    }

    private func text(_ tryOut: WizardTryOut) -> Binding<String> {
        switch tryOut {
        case .layout:   return $layoutText
        case .errorFix: return $errorFixText
        case .voice:    return $voiceText
        }
    }
}
