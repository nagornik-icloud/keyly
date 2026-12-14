import SwiftUI

/// Quiet row under the snippet list: "Bring over macOS text replacements" with the number that
/// would become new snippets. Shown only while there is something to bring over, so it is never
/// a button that does nothing and goes away once everything is in Keyly.
struct TextReplacementImportRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.fgDim)
                Text("snippets.import.button".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.s)
                // The number says what it counts on hover — a bare "3" next to the label.
                CountBadge(count: count)
                    .help("snippets.import.count".loc(count))
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.keylyPlain)
        .keylyHoverHighlight()
        .help("snippets.import.help".loc)
        .accessibilityIdentifier("keyly.snippets.importTextReplacements")
    }
}
