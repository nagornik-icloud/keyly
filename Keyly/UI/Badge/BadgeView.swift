import SwiftUI

/// A short message at the caret: "No input field", "No errors found", "Fixing…".
/// Quiet and minimal — not a dialog but a hint for a couple of seconds.
///
/// **Contract:** one short line (≤ `maxCharacters`; the limit matches the width ceiling), no action.
/// Longer or with a button — that's a toast (`VoiceErrorToastController`), which has room and a click.
/// Otherwise the two surfaces grow toward each other, and a status cut mid-word reads like debug output.
///
/// Non-interactive on purpose: the badge window ignores the mouse (`ignoresMouseEvents`), otherwise the
/// click with which the user returns to work is eaten by the badge (so there is no "click to close").
struct BadgeView: View {

    /// The contract limit lives in `BadgeText` — next to the strings themselves and where the
    /// unit test checks it. Duplicating the number in the view is not allowed: it would drift.
    static let maxCharacters = BadgeText.maxCharacters

    /// The look of a line. Which line gets which look is decided by `BadgeMessage` (`BadgeText`),
    /// not at the call site.
    enum Kind: Equatable {
        case info       // done: what was asked happened
        case warning    // didn't do what was asked
        case progress   // working, please wait
        case neutral    // nothing done and nothing wrong: cancelled, nothing to act on

        /// The kind is encoded by SHAPE, not only by color: info and progress differed by just a
        /// pulse, and with "reduce motion" the animation is off — so the difference literally
        /// disappeared in the real product.
        var symbol: String {
            switch self {
            case .info:     return "checkmark"
            case .warning:  return "exclamationmark.triangle.fill"
            case .progress: return "hourglass"
            case .neutral:  return "minus"
            }
        }

        var tint: Color {
            switch self {
            case .info:     return Theme.Colors.success
            case .warning:  return Theme.Colors.warning
            // Gray like "working", but drawn as a hollow ring (`StatusDot`): the pulse alone
            // vanished on a still frame and with "Reduce motion".
            case .progress, .neutral: return Theme.Colors.fgMuted
            }
        }
    }

    let text: String
    let kind: Kind
    /// Width cap of the text, as the toast's: a long status wraps instead of stretching.
    static let maxTextWidth: CGFloat = 380
    /// The widest the plate gets: the capped text, the dot and the paddings of `body`. The window
    /// is sized from this, not from a number of its own — a separate 380pt window cap had drifted
    /// 52pt below the plate at the largest text.
    static let maxPlateWidth: CGFloat = maxTextWidth + StatusDot.size + Theme.Space.m + 2 * Theme.Space.l
    /// `true` in snapshot mode: `ImageRenderer` doesn't capture live animations, so the "working"
    /// dot is drawn still instead of a random frame of its pulse.
    var snapshot: Bool = false
    /// `false` when the caller provides the shadow margin (the QA exporter adds its own padding).
    var insetForShadow: Bool = true

    var body: some View {
        // A CAPSULE in the style of the dictation badge — the same look as the toast.
        //
        // This is the surface that users perceive as a toast: "No speech heard" comes as a badge
        // (`showBadge(BadgeText.nothingHeard)`), not a toast. The old look had a 17pt icon, an
        // all-caps "FAILED" title and text — three levels of styling for one phrase.
        //
        // There is NO title anymore, and not only for quietness: "FAILED" also appeared above
        // normal outcomes like "text on clipboard" — i.e. it shouted failure where everything
        // worked. The state is now carried by a colored dot, the same component as the toast's.
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            StatusDot(kind: kind, snapshot: snapshot)
            // Measured AT the capped width (`CappedWidthLayout`), like the toast: under the plate's
            // `.fixedSize()` a `frame(maxWidth:)` cut the width after the text had measured itself
            // on one line, so a two-line badge got a one-line plate.
            CappedWidthLayout(maxWidth: Self.maxTextWidth) {
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.fg)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .keylyPillPlate()
        .fixedSize()
        .padding(insetForShadow ? Theme.Elevation.pillShadowMargin : 0)
    }

    /// Fixed-width slot: otherwise the plate jitters horizontally when the kind changes
    /// (symbols of different widths), while the "Fixing… → No errors found" transition should happen in place.
    @ViewBuilder
    private var indicator: some View {
        Group {
            if kind == .progress && !snapshot {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: kind.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(kind.tint)
                    .frame(width: 14, height: 14)
            }
        }
        // Align to the first line of text, not the plate center, and to the middle of the x-height,
        // not under the baseline — otherwise the indicator reads as a "dropped" punctuation mark.
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
    }
}

extension BadgeView {
    /// The badge for a message: its text and the look the message carries.
    init(_ message: BadgeMessage, snapshot: Bool = false) {
        self.init(text: message.text, kind: message.kind, snapshot: snapshot)
    }
}

// gate probe
