import SwiftUI

/// "This shortcut is already taken by …" under the hotkey field, with "Reassign" and a close cross.
///
/// A standalone view (the project rule for gallery components): the state lives only after a
/// taken combination is pressed, and the QA catalog renders exactly this view — one source with
/// the real field.
///
/// As wide as the place it is given, not a 360pt column. Capped, the sentence broke into two or
/// three short lines with the card empty beside it, and "Reassign" sat under the icon instead of
/// under the text, reading as a separate element.
struct HotKeyConflictBannerView: View {
    let conflict: KeylyHotKeyField.Conflict

    var body: some View {
        // One line when the sentence and "Reassign" fit side by side; otherwise "Reassign" goes on its
        // own line under the TEXT. Never inline next to a wrapped sentence: there the link landed in
        // the middle of it — "This combination is already used for [Reassign] / the Voice module" —
        // and read neither as the holder's name nor as a button.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                icon
                message.fixedSize()
                reassignButton
                Spacer(minLength: Theme.Space.s)
                closeButton
            }
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                icon
                VStack(alignment: .leading, spacing: 6) {
                    message.fixedSize(horizontal: false, vertical: true)
                    reassignButton
                }
                Spacer(minLength: Theme.Space.s)
                closeButton
            }
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.danger.opacity(0.12))
        )
    }

    private var icon: some View {
        Image(systemName: "exclamationmark.octagon.fill")
            .font(.system(size: 11))
            .foregroundStyle(Theme.Colors.danger)
    }

    private var message: some View {
        Text(conflict.message)
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Colors.fg)
            .multilineTextAlignment(.leading)
    }

    /// NOT `.buttonStyle(.link)`: it draws in system blue, and in the conflict frame it is the only
    /// colored spot in the whole monochrome product — it reads as a foreign element rather than a
    /// Keyly action.
    @ViewBuilder
    private var reassignButton: some View {
        if let onReassign = conflict.onReassign {
            Button(action: onReassign) {
                Text("hotkey.conflict.reassign".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.accent)
                    .underline()
            }
            .buttonStyle(.keylyPlain)
        }
    }

    /// `.plain` with its own padding, not `.borderless`: the system style gave a target the size of
    /// the 9pt glyph, and `ImageRenderer` draws it as a yellow placeholder, so the catalog frame of
    /// this banner showed a broken cross that the product does not have.
    private var closeButton: some View {
        Button {
            conflict.onDismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.Colors.fgDim)
                .padding(Theme.Space.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.keylyPlain)
        .help("common.close".loc)
        .accessibilityLabel("common.close".loc)
    }
}
