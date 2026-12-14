import SwiftUI

/// The close cross of a Keyly window — one look for both windows that have no traffic-light
/// buttons, settings and the first-launch guide.
///
/// There were two copies: a 16pt circle in the top-left corner of the settings window and a 26pt
/// circle on the right of the guide's header — the same action drawn two ways in two windows of one
/// app. Both now stand top-left, where a Mac window keeps its close button; the placement is the
/// caller's, the look is this.
///
/// The circle is 16pt so it does not outweigh the content next to it; the click target keeps the
/// product minimum of 26pt (`iconHitArea`), which also gives the hover hint.
struct WindowCloseButton: View {
    let action: () -> Void

    /// Where macOS centers a window's close button, from the top AND the left edge: measured on
    /// macOS 27 — a 14pt button at 9,9 in both a plain and a full-size-content window. The cross
    /// used to sit 15pt from the left and 6pt from the top (centered on the sidebar icons), and
    /// read as stuck on rather than in the corner.
    static let systemCenterFromEdge: CGFloat = 16
    /// Padding from the window's top and left edge to the 26pt click target, so the circle's center
    /// lands on `systemCenterFromEdge`. Both windows place the cross with it.
    static let cornerPadding: CGFloat = systemCenterFromEdge - 13

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Theme.Colors.fgMuted)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Theme.Colors.surfaceHover))
                .overlay(Circle().stroke(Theme.Colors.borderStrong, lineWidth: 1))
                .iconHitArea("common.close".loc)
        }
        .buttonStyle(.plain)
        // No focus ring around the cross: it is not a field, and the olive ring read as a selection.
        .focusEffectDisabled()
    }
}
