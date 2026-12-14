import SwiftUI

/// Step number in a circle — the numbering of steps on a screen ("Voice" in three steps, the guide).
///
/// Moved unchanged out of the DEBUG mockups, so the product draws the step exactly as the
/// chosen mockup did.
struct KeylyStepNumber: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(Theme.Typography.mono(11, .semibold))
            .foregroundStyle(Theme.Colors.fg)
            .frame(width: 20, height: 20)
            .background(Theme.Colors.surfaceHover, in: Circle())
            .overlay(Circle().stroke(Theme.Colors.borderStrong, lineWidth: 1))
    }
}
