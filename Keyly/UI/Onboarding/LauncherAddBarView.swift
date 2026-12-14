import SwiftUI

/// How things get into the launcher list: the screen's main button for an app, the drag from
/// Finder named right next to it, and a link as a quiet, labeled second row.
///
/// It used to be upside down: "+ Add app" was an 11pt grey caption in the corner of the section
/// title, while the link field below ran the full width inside a second frame. A newcomer saw the
/// big field and assumed apps are added by pasting something into it; the real way was the small
/// caption. The field also carried the drag hint in its placeholder ("https://… or dragged from
/// Finder"), so the one field described two different ways at once.
///
/// A standalone view so the QA gallery renders the same thing the screen shows. `snapshot: true`
/// draws the field as `Text`: `ImageRenderer` does not capture a live `TextField`.
struct LauncherAddBarView: View {
    @Binding var linkDraft: String
    let canAddLink: Bool
    let onAddApp: () -> Void
    let onAddLink: () -> Void
    var snapshot: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.m) {
                Button(action: onAddApp) {
                    Label("launcher.add".loc, systemImage: "plus")
                }
                .buttonStyle(KeylyPrimaryButtonStyle())
                .fixedSize()
                .accessibilityIdentifier("keyly.launcher.addApp")
                // The open panel takes apps only; files and folders get here by dragging. Said
                // next to the button, not hidden in the link placeholder.
                Text("launcher.add.drop".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            // A link is the third kind of target ("open a playlist" is the same one-key scenario
            // as "open an app"), and the open panel cannot pick one. One frame — the field's own.
            HStack(spacing: Theme.Space.s) {
                Text("launcher.link.label".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize()
                linkField
                Button("launcher.link.add".loc, action: onAddLink)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .fixedSize()
                    .disabled(!canAddLink)
            }
        }
    }

    @ViewBuilder
    private var linkField: some View {
        if snapshot {
            // Same box as `KeylyTextFieldStyle`; the placeholder in its real color.
            Text(linkDraft.isEmpty ? "launcher.link.placeholder".loc : linkDraft)
                .font(Theme.Typography.body)
                .foregroundStyle(linkDraft.isEmpty ? Theme.Colors.fgMuted : Theme.Colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .keylyFieldBox()
        } else {
            // The placeholder gets its own muted color: an empty field painted in the text color
            // reads as already filled in, next to a dimmed "Add".
            TextField(text: $linkDraft,
                      prompt: Text("launcher.link.placeholder".loc).foregroundStyle(Theme.Colors.fgMuted)) {
                Text("launcher.link.label".loc)
            }
            .textFieldStyle(KeylyTextFieldStyle())
            .onSubmit(onAddLink)
        }
    }
}
