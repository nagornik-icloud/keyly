import SwiftUI

/// Snippet text with the placeholder chips above it.
///
/// One view for both because the chips need the editor's caret: a chip puts its token where the
/// caret is, or over the selection. They used to append to the end of the text instead.
/// The caret lives in `@State` HERE — it belongs to this editor, not to the whole window, and the
/// screen re-creates this view per snippet (`.id`), so a caret never carries over to another
/// snippet's text.
struct SnippetContentEditor: View {
    @Binding var content: String
    @State private var selection: TextSelection?

    /// The field's lowest height, frame included (≈ six lines): an empty or one-line snippet
    /// still reads as a place to write, not as a single-line input.
    static let minFieldHeight: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            chips
            editor
        }
    }

    /// Placeholder chip buttons ABOVE the text field.
    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(SnippetPlaceholders.Token.allCases, id: \.rawValue) { token in
                let spelling = SnippetPlaceholders.Token.preferred(
                    token, language: Locale.preferredLanguages.first ?? "en")
                Button {
                    insert(spelling)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: token.icon).font(.system(size: 9))
                        Text(token.titleKey.loc).font(Theme.Typography.mono(10))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.Colors.surfaceHover))
                    .foregroundStyle(Theme.Colors.fgMuted)
                }
                .buttonStyle(.keylyPlain)
                .help("snippets.placeholder.hint".loc(spelling))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.m)
        .padding(.bottom, Theme.Space.s)
    }

    /// The field is as tall as its text, measured by a hidden copy of that text.
    ///
    /// `TextEditor` can't say how tall its text is: upward it reports a height for all possible
    /// text (measured: 1257pt). So an invisible `Text` with the same font, at the same width, sets
    /// the height, and the editor is laid over it. Offered less than the text needs (the window is
    /// full), the copy takes what it is offered, and the editor scrolls inside. One spare line
    /// keeps the next line in view while typing, before the field grows to it.
    private var editor: some View {
        Text(content + "\n ")
            .font(Theme.Typography.body)
            // The editor's own line padding, so both wrap at the same width.
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity,
                   minHeight: Self.minFieldHeight - Theme.Space.s * 2,
                   alignment: .topLeading)
            .hidden()
            .overlay {
                TextEditor(text: $content, selection: $selection)
                    .font(Theme.Typography.body)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("snippets.editor.content".loc)
            }
            .padding(Theme.Space.s)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                    .fill(Theme.Colors.surfaceHover)
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                        .stroke(Theme.Colors.border, lineWidth: 1))
            )
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.m)
            .frame(maxWidth: .infinity)
    }

    private func insert(_ spelling: String) {
        let result = SnippetPlaceholders.inserting(spelling, into: content, at: selectedRange)
        content = result.text
        // The caret goes right after the token, as if it had been typed: two chips in a row
        // ("Date", then "Time") land one after the other, not one inside the other.
        selection = TextSelection(insertionPoint: result.caret)
    }

    /// The caret or the selection as a single range. Several selected ranges (⌘-drag) are rare
    /// here; the token replaces the first of them.
    private var selectedRange: Range<String.Index>? {
        guard let selection else { return nil }
        switch selection.indices {
        case .selection(let range):
            return range
        case .multiSelection(let ranges):
            return ranges.ranges.first
        @unknown default:
            return nil
        }
    }
}
