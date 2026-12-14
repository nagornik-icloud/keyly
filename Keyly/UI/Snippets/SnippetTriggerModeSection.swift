import SwiftUI

/// When an abbreviation fires — "after space or Enter" or "right away" — folded under "Details".
///
/// The choice used to sit open in every editor with two sentences of explanation:
/// the default suits almost everyone, yet a new snippet looked like it needed a third
/// decision besides text and abbreviation. Folded, the header still says the current mode on
/// the right, so an old snippet that fires "right away" doesn't hide that.
struct SnippetTriggerModeSection: View {
    @Binding var mode: Snippet.TriggerMode
    @State private var isExpanded: Bool

    init(mode: Binding<Snippet.TriggerMode>, initiallyExpanded: Bool = false) {
        _mode = mode
        _isExpanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            keylyDisclosureHeader(title: "snippets.editor.details".loc, isExpanded: $isExpanded)
                .overlay(alignment: .trailing) {
                    if !isExpanded {
                        Text(summary)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.fgDim)
                            .lineLimit(1)
                            // The whole header row stays one click target.
                            .allowsHitTesting(false)
                    }
                }
            if isExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    // Our own segmented control, full width like the other editor controls; the
                    // system one showed the selected mode at a 28-step brightness difference.
                    KeylySegmented(
                        selection: $mode,
                        options: [(.afterSeparator, "snippets.mode.afterSeparator".loc),
                                  (.immediate, "snippets.mode.immediate".loc)]
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text(mode == .afterSeparator
                         ? "snippets.mode.afterSeparator.hint".loc
                         : "snippets.mode.immediate.hint".loc)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var summary: String {
        mode == .afterSeparator
            ? "snippets.mode.summary.afterSeparator".loc
            : "snippets.mode.summary.immediate".loc
    }
}
