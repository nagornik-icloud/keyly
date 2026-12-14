import SwiftUI

/// The hotkey field at rest, drawn without the recorder — for QA frames and layout probes.
///
/// `ImageRenderer` does not capture the recorder's `NSView` (it comes out as a yellow placeholder),
/// so snapshots draw this instead. It is measured by the live field's own numbers — font, inset,
/// minimum width, box (`HotKeyRecorderNSView`, `hotKeyFieldBox`): the stand-ins it replaces kept the
/// retired fixed 140–170pt box after the field started hugging its value, so their frames judged a
/// layout that no longer existed.
struct HotKeyFieldSnapshot: View {
    let combo: KeyCombo?

    var body: some View {
        ZStack {
            // An empty field reserves room for the recording prompt too, as the live one does.
            if combo == nil {
                label("hotkey.recorder.listening".loc).hidden()
            }
            label(combo?.description ?? "hotkey.recorder.set".loc)
                // The live label's tones (`HotKeyRecorderNSView.updateLabel`).
                .foregroundStyle(Color.white.opacity(combo == nil ? 0.40 : 0.92))
        }
        .padding(.horizontal, HotKeyRecorderNSView.textInset)
        .frame(minWidth: HotKeyRecorderNSView.minWidth)
        .frame(height: Theme.Size.control)
        .hotKeyFieldBox()
        .fixedSize()
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(Theme.Typography.keys(13, .medium))
            .lineLimit(1)
    }
}
