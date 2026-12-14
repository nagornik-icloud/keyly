import SwiftUI

/// A wrapping text at the NARROWEST width that keeps the line count it has at `maxWidth`.
///
/// `CappedWidthLayout` gives every wrapped text the whole ceiling. A two-line toast therefore took
/// 380 pt even when its second line was half as long: 50–70 pt of empty plate on the right against
/// 16 pt on the left (measured on toast-01 and toast-05), and the plate stopped hugging its text.
/// Here the height at the ceiling is measured first, then the width is narrowed by bisection to the
/// smallest that still gives that height: the lines even out and the plate hugs them. A text that
/// fits on one line keeps its own width.
///
/// Built ON `CappedWidthLayout` (first estimate, placement, baselines), not as a copy of it.
struct BalancedWidthLayout: Layout {
    let maxWidth: CGFloat

    private var capped: CappedWidthLayout { CappedWidthLayout(maxWidth: maxWidth) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let full = capped.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
        guard let text = subviews.first, full.width >= capped.cap(proposal) else { return full }
        // Half a point of slack: text heights are fractional, and a rounding wobble must not read
        // as "one more line".
        func keepsLines(_ width: CGFloat) -> Bool {
            text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height <= full.height + 0.5
        }
        var tooNarrow: CGFloat = 0
        var fits = full.width
        while fits - tooNarrow > 1 {
            let middle = ((tooNarrow + fits) / 2).rounded(.down)
            if keepsLines(middle) { fits = middle } else { tooNarrow = middle }
        }
        return CGSize(width: fits, height: full.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        capped.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        capped.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}
