import SwiftUI

/// Soft fade at the TOP and BOTTOM edges of the content area.
///
/// Goal: the top and bottom of the window had black lines cutting off content — a smooth
/// gradient was wanted instead of a hard border.
///
/// HISTORY MATTERS. A fade was tried before and rejected as "a foreign black bar covering
/// content". The difference now is fundamental — that bar was SOLID and always present,
/// while this gradient goes from transparent to the background and occupies a narrow edge.
/// So this does not reverse the earlier decision but refines it: "a hard cut is bad, a solid
/// bar is bad too, what's needed is a smooth transition".
///
/// The gradient is drawn ON TOP of content and does not catch the mouse: clickable rows live under it.
struct ContentEdgeFade: ViewModifier {
    /// The color the content fades into: the surface right under the scroll view. The window
    /// fades into its background; the result panel into its own plate fill.
    var color: Color = Theme.Colors.bg

    /// Fade height.
    ///
    /// It was 20pt, and the gradient was reported as invisible. Measuring a real window
    /// confirmed it: over 20pt the background (#070707) and card surface (#0d0d0d) differ
    /// by 6 values out of 255 — the transition exists in pixels but not for the eye.
    /// Over such a distance the fade only eats the edge of a row.
    ///
    /// The color stays THE BACKGROUND COLOR, not darker: a band darker than the background was
    /// already rejected ("a foreign black bar"). Visibility comes from length, not
    /// darkening — over empty space the band is still not visible at all.
    var fade: CGFloat = 44

    /// Whether we have scrolled away from the very top. The top fade is needed ONLY then.
    ///
    /// While it was always on, on an unscrolled screen it lay over the header, which nothing
    /// obstructed: the header looked smudged, and that read as a rendering defect, not as a
    /// hint of continuation. The bottom edge looked fine precisely because content really
    /// continued below it.
    @State private var scrolledFromTop = false

    /// Whether some content is still below the bottom edge. The bottom fade is needed ONLY then —
    /// the same rule as the top one, the band means "there is more". Always on, it lay over the
    /// pinned "Bring over macOS text replacements" row under the snippet list, where there was
    /// nothing to scroll: the action looked switched off (2.3:1 contrast). That is also why the
    /// modifier sits on each scroll view, not on the whole window: the band belongs to what
    /// scrolls, not to what is pinned below it.
    @State private var moreBelow = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: EdgeState.self) { geo in
                // At REST `contentOffset.y` equals MINUS the top inset, not zero: the inset comes
                // from the window safe area and `contentMargins` (24pt). Comparing with
                // "+ insets.top" required scrolling TWO insets (~100pt) before the top fade
                // turned on — exactly the observed bug: the header already cut off by the edge,
                // and no gradient yet. Zero is offset + inset.
                //
                // Below: the content's own height against the bottom of the VISIBLE rect. Not
                // `contentOffset + containerSize`: the container excludes the content margins, and
                // that sum put the edge 48pt too high (measured offscreen: 500pt frame, 24pt margins
                // → container 452, visible rect −24…476). Content that ends inside the bottom margin
                // is all on screen — no band.
                //
                // 2pt margin: a fractional offset when scrolling stopped caused flicker.
                EdgeState(away: geo.contentOffset.y + geo.contentInsets.top > 2,
                          below: geo.contentSize.height - geo.visibleRect.maxY > 2)
            } action: { _, state in
                scrolledFromTop = state.away
                moreBelow = state.below
            }
            .overlay(alignment: .top) {
                EdgeFadeBand(color: color, height: fade, edge: .top)
                    .opacity(scrolledFromTop ? 1 : 0)
                    .animation(KeylyMotion.standard, value: scrolledFromTop)
            }
            .overlay(alignment: .bottom) {
                EdgeFadeBand(color: color, height: fade, edge: .bottom)
                    .opacity(moreBelow ? 1 : 0)
                    .animation(KeylyMotion.standard, value: moreBelow)
            }
    }

    private struct EdgeState: Equatable {
        let away: Bool
        let below: Bool
    }
}

/// The band itself: from the surface color at the edge to transparent. Shared by the scrolling
/// modifier and by renders without a scroll view (`ImageRenderer` draws none), so a QA frame shows
/// the same band the product draws.
struct EdgeFadeBand: View {
    let color: Color
    let height: CGFloat
    let edge: VerticalEdge

    var body: some View {
        LinearGradient(
            colors: [color, color.opacity(0)],
            startPoint: edge == .top ? .top : .bottom,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: height)
        // The WINDOW EDGE, not the safe area — otherwise the gradient fades the wrong border.
        //
        // The app window uses `.fullSizeContentView`: scroll content reaches the very top of the
        // window, but the overlay lays out INSIDE the safe area and sat ~28pt lower — under the
        // title bar strip. The result: the top ~28pt of content were sharp and unfaded, a LINE
        // was visible at the border, and the gradient started "in the wrong place" — mid-text.
        //
        // The same class was already caught on the close cross (`OnboardingView.closeButton`):
        // insets match only when measured from the same edge.
        .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
        .allowsHitTesting(false)
    }
}

extension View {
    func contentEdgeFade(color: Color = Theme.Colors.bg, fade: CGFloat = 44) -> some View {
        modifier(ContentEdgeFade(color: color, fade: fade))
    }
}
