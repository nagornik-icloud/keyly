import SwiftUI

/// Lays out a wrapping text at its natural width, but no wider than `maxWidth`, and reports the
/// height the text takes AT THAT WIDTH.
///
/// Why a layout and not `.frame(maxWidth:)` under `.fixedSize()`. A floating plate is sized to
/// content, so it sits under `.fixedSize()`, which proposes NO width. The text then measures
/// itself on one line, `frame(maxWidth:)` cuts the width afterwards, but the height stays
/// one line: the text wraps inside a one-line plate. Measured on `toast-01-error`: a two-line
/// toast was 42pt tall like a one-line one, the second line 5pt from the edge, and three lines
/// spilled out of the capsule onto the other app's window.
///
/// Here width and height are measured in one pass and agree by construction: first the natural
/// one-line width, capped at `maxWidth`, then the height for exactly that width.
///
/// A width the parent OFFERS caps it too. Under `.fixedSize()` (the plates) nothing is offered and
/// only `maxWidth` counts; inline in a narrow column (the single-key notice under a shortcut field)
/// the text must wrap at the column, not run past it.
struct CappedWidthLayout: Layout {
    let maxWidth: CGFloat

    /// The ceiling for this proposal: `maxWidth`, or less when the parent offers less.
    func cap(_ proposal: ProposedViewSize) -> CGFloat {
        min(maxWidth, proposal.width ?? .infinity)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let width = min(ceil(text.sizeThatFits(.unspecified).width), cap(proposal))
        let height = text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: ceil(height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// Forwards the text's baselines: the plate aligns its status dot to the FIRST line
    /// (`.firstTextBaseline`), and without this a custom layout reports no baseline at all.
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        guard let text = subviews.first else { return nil }
        let dimensions = text.dimensions(in: ProposedViewSize(width: bounds.width, height: nil))
        return bounds.minY + dimensions[guide]
    }
}
