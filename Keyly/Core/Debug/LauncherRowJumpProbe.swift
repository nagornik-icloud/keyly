#if DEBUG
import SwiftUI
import Carbon.HIToolbox

/// Structural copy of the launcher row for measuring the hotkey field SHIFT.
///
/// The live `KeylyHotKeyField` can't be captured in two states: the warning lives in `@State`
/// and appears only after a real key press, which `ImageRenderer` doesn't do. So the row
/// LAYOUT is replicated here (name + `Spacer()` + field column) with the same right-edge
/// pinning, and the message is toggled by a flag.
///
/// What is checked: between the `launcher-row-quiet` and `launcher-row-notice` frames the
/// field's right edge must stay on the same pixel. The field used to jump left by about
/// 200pt — out from under the cursor that had just clicked it.
struct LauncherRowJumpProbe: View {
    let withNotice: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Text("Telegram")
                .font(Theme.Typography.bodyEmphasis)
                .foregroundStyle(Theme.Colors.fg)
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                // Take the key from the product, not a literal: while this said "Rew", the probe
                // frame survived the F-row renaming and showed a label the product no longer has.
                // The field is the product's stand-in too: a copied 160pt box outlived the field
                // starting to hug its value.
                HotKeyFieldSnapshot(combo: KeyCombo(keyCode: NXKeyType.rewind, modifiers: [], isSystemKey: true))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if withNotice {
                    BareKeyNoticeView(message: "hotkey.bare.system".loc("key.action.player".loc))
                }
            }
        }
        .padding(Theme.Space.m)
        .background(Theme.Colors.surface)
        .preferredColorScheme(.dark)
    }
}

#endif
