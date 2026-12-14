import SwiftUI

extension View {
    /// The plate of every floating CAPSULE: the badge, the toast and both dictation pills.
    ///
    /// One recipe instead of four copies. The fill and the two-layer shadow used to be pasted into
    /// each view, so a change to the capsule's look meant four edits that drift apart. The shape is
    /// a parameter because a toast past three lines turns into a card (`ToastPlateShape`);
    /// everything else is the same surface.
    ///
    /// NO edge: the shadow holds the shape. A thin gray edge was tried twice and rejected both
    /// times once seen live — it reads as an outline around a sticker, not as a floating plate.
    func keylyPillPlate<S: InsettableShape>(_ shape: S) -> some View {
        modifier(PillPlateModifier(shape: shape))
    }

    /// `.circular`, not the default capsule: on this macOS the default draws its ends with flat
    /// "ears" (9 variants checked, the toggle in `KeylyUI`).
    func keylyPillPlate() -> some View {
        keylyPillPlate(Capsule(style: .circular))
    }
}

private struct PillPlateModifier<S: InsettableShape>: ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        content.background(
            shape
                .fill(Theme.Elevation.fill)
                .shadow(color: .black.opacity(Theme.Elevation.pillShadowOpacity),
                        radius: Theme.Elevation.pillShadowRadius,
                        y: Theme.Elevation.pillShadowY)
                .shadow(color: .black.opacity(Theme.Elevation.pillContactOpacity),
                        radius: Theme.Elevation.pillContactRadius,
                        y: Theme.Elevation.pillContactY)
        )
    }
}
