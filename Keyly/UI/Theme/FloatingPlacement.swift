import CoreGraphics

/// Where a floating panel opened by a hotkey (snippet palette, cheatsheet) appears: ONE rule.
///
/// Top center, 18% of the visible height below the top edge, like system search: that is where
/// eyes look for it, while the screen center is where the text being worked on usually is.
/// The cheatsheet used to open dead center while the palette opened near the top, so two
/// neighbouring surfaces appeared in two places and the eye had to search anew each time.
///
/// Pure geometry without AppKit, so the rule is unit-tested.
enum FloatingPlacement {

    static let topInsetFraction: CGFloat = 0.18

    /// Bottom-left origin (AppKit screen coordinates) for a panel of `size` on a screen with the
    /// visible frame `visible`. Clamped to the visible frame: a tall panel on a short screen
    /// must not slide off the bottom or the left edge.
    static func nearTop(size: CGSize, in visible: CGRect) -> CGPoint {
        let x = visible.midX - size.width / 2
        let y = visible.maxY - size.height - visible.height * topInsetFraction
        return CGPoint(x: max(visible.minX, x), y: max(visible.minY, y))
    }
}
