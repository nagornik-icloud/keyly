import SwiftUI

/// The status dot of a badge and a toast — one component, so the two surfaces that appear in the
/// same spot can't color one state two ways.
///
/// The color comes from ONE table, `BadgeView.Kind.tint`: done is green, "didn't do it, here is
/// why" is yellow, working is gray, and "nothing done, nothing wrong" (cancelled) is a HOLLOW gray
/// ring of the same size. Red is not in it: red is the recording dot, and a red error
/// toast showing up where the recording pill just was read as "still recording".
///
/// "Working" MOVES: a still gray dot through a long request reads as a hang. The pulse is drawn
/// from the clock (`TimelineView`), not a repeat-forever animation, so it stops in the same frame
/// the badge turns from "Fixing…" into the result. It is off with system "Reduce motion" and in a
/// snapshot (`ImageRenderer` draws one frame).
struct StatusDot: View {
    let kind: BadgeView.Kind
    var snapshot = false

    static let size: CGFloat = 8
    /// One pulse, dim to bright and back, in seconds — the tempo of the recording dot.
    private static let period: Double = 1.1

    private var pulses: Bool { kind == .progress && !snapshot && !KeylyMotion.isReduced }

    /// Line of the neutral ring.
    private static let ringWidth: CGFloat = 1.5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !pulses)) { context in
            mark
                .frame(width: Self.size, height: Self.size)
                .opacity(pulses ? Self.opacity(at: context.date.timeIntervalSinceReferenceDate) : 1)
        }
        .frame(width: Self.size, height: Self.size)
        // Centered on the capital letters of the first line, not hanging under them: with
        // `bottom - 1` the dot sat 1.75 pt below the middle of "Done" (measured on badge-short).
        // A 13 pt line has caps ~9.3 pt tall, so the dot's center goes ~4.6 pt above the baseline.
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 0.6 }
    }

    /// "Cancelled" and "Working" share the gray, so they differ by SHAPE: a still gray dot told
    /// "Cancelled" from "Fixing…" only by the pulse, which a still frame and "Reduce motion"
    /// don't have (badge-short vs badge-progress). A ring keeps the dot language.
    @ViewBuilder
    private var mark: some View {
        if kind == .neutral {
            Circle().strokeBorder(kind.tint, lineWidth: Self.ringWidth)
        } else {
            Circle().fill(kind.tint)
        }
    }

    private static func opacity(at time: TimeInterval) -> Double {
        let wave = (sin(time * 2 * .pi / period) + 1) / 2
        return 0.3 + 0.7 * wave
    }
}
