import CoreGraphics

/// Where the "Show" result panel of a custom module appears (at the caret).
///
/// Pure geometry, without a screen: the decisions "under the caret or above it", "inside the
/// visible area" and "centre when there is no caret" are checked by tests, not by eye.
enum ResultPanelPlacement {

    /// Distance between the caret line and the panel, and between the panel and the screen edge.
    static let gap: CGFloat = 8

    /// AX rectangle (top-left origin of the PRIMARY screen) → Cocoa (bottom-left origin).
    static func cocoaRect(fromAX rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Bottom-left corner of the panel, in Cocoa coordinates.
    ///
    /// - Parameters:
    ///   - size: size of the visible panel (without the shadow margin).
    ///   - caret: caret rectangle in Cocoa coordinates; `nil` when the caret is unknown.
    ///   - visible: visible frame of the screen the panel goes to.
    ///
    /// UNDER the caret line, left edge at the caret: the eye is already there, and the line being
    /// worked on stays readable. No room below → above the line. Always clamped to the visible
    /// area: a caret near the screen edge must not push the panel off screen. No caret → the
    /// centre of the screen.
    static func origin(size: CGSize, caret: CGRect?, visible: CGRect) -> CGPoint {
        guard let caret else {
            return CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        }
        var y = caret.minY - gap - size.height
        if y < visible.minY + gap {
            y = caret.maxY + gap
        }
        let x = min(max(caret.minX, visible.minX + gap), visible.maxX - size.width - gap)
        y = min(max(y, visible.minY + gap), visible.maxY - size.height - gap)
        return CGPoint(x: x, y: y)
    }
}
