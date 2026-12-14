import SwiftUI

/// A snippet abbreviation — the text a person TYPES — drawn one way everywhere: monospaced on a
/// filled capsule, no outline.
///
/// It used to have three looks: a keycap outline in the palette list, small grey
/// text in the palette preview and the snippet list, a filled capsule in the editor. The outline
/// is the product's sign for "press" (shortcuts in the cheatsheet and on Overview), and an
/// abbreviation is typed, not pressed — so the outline stays with shortcuts only.
struct AbbreviationTag<Accessory: View>: View {
    let text: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(Theme.Typography.mono(11))
                .foregroundStyle(Theme.Colors.fg)
                .lineLimit(1)
            accessory()
        }
        .padding(.leading, 8)
        // A trailing accessory (the editor's ✕) brings its own side bearing.
        .padding(.trailing, Accessory.self == EmptyView.self ? 8 : 5)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.Colors.accent.opacity(0.16)))
        .fixedSize()
    }
}

extension AbbreviationTag where Accessory == EmptyView {
    init(text: String) {
        self.init(text: text) { EmptyView() }
    }
}

/// How a snippet is called, in one line: its abbreviations as tags and its shortcut as a keycap.
///
/// The palette row, the palette preview and the snippet list show the same line, so it shapes
/// itself to the width it gets instead of overflowing: all abbreviations and the shortcut, then
/// fewer abbreviations, then the abbreviations alone. Before, the snippet list showed a 9pt
/// keyboard glyph instead of the shortcut, which a newcomer can't read.
struct SnippetCallLine: View {
    let triggers: [String]
    let shortcut: String?
    var alignment: Alignment = .leading

    var body: some View {
        let shown = triggers.filter { !$0.isEmpty }
        ViewThatFits(in: .horizontal) {
            if let shortcut {
                line(shown, shortcut)
                if shown.count > 2 { line(Array(shown.prefix(2)), shortcut) }
                if shown.count > 1 { line(Array(shown.prefix(1)), shortcut) }
            }
            line(shown, nil)
            if shown.count > 2 { line(Array(shown.prefix(2)), nil) }
            if shown.count > 1 { line(Array(shown.prefix(1)), nil) }
            if let shortcut { line([], shortcut) }
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    /// Each tag says on hover what it is: an abbreviation is typed, a shortcut is pressed — two
    /// capsules side by side, and a newcomer could not tell which is which.
    private func line(_ tags: [String], _ shortcut: String?) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(tags.enumerated()), id: \.offset) {
                AbbreviationTag(text: $0.element)
                    .help("snippets.call.abbreviation".loc($0.element))
            }
            if let shortcut {
                HotkeyChip(text: shortcut)
                    .help("snippets.call.shortcut".loc(shortcut))
            }
        }
        .fixedSize()
    }
}
