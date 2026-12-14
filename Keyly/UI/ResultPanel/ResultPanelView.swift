import AppKit
import SwiftUI

/// The "Show" result of a custom module: the model's answer with "Insert / Copy / Close".
///
/// It used to be an info toast: eight seconds, no buttons, the text could not be selected, and a
/// paid answer (a summary, a translation) disappeared for good before it was read. Here the panel
/// stays until it is closed, the text is selectable and scrolls, and each way out is a button.
///
/// A standalone view so the QA catalog can render the same panel the product shows.
struct ResultPanelView: View {
    /// Module name: several modules may show results, and the panel must say whose answer it is.
    let title: String
    let text: String
    var onInsert: () -> Void = {}
    var onCopy: () -> Void = {}
    var onClose: () -> Void = {}
    /// QA render: `ImageRenderer` draws no `ScrollView` (AppKit-backed), so the text is drawn
    /// plainly and clipped to the same height.
    var snapshot: Bool = false

    static let width: CGFloat = 440
    /// Above this the text scrolls: a long answer must not grow the panel past the screen.
    static let maxTextHeight: CGFloat = 320
    /// The band at the text's bottom edge while more text is below (no scroll bars in the app:
    /// a gradient at the edge says "there is more"). Shorter than the window's 44: the panel's
    /// text area is 320pt, and 44 would veil more than two of its lines.
    static let edgeFade: CGFloat = 28
    /// The AppKit twin of `Theme.Typography.body`, for measuring.
    private static let font = NSFont.systemFont(ofSize: 13)

    private var textWidth: CGFloat { Self.width - 2 * Theme.Space.l }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fgMuted)
                Text(title)
                    .font(Theme.Typography.bodyEmphasis)
                    .foregroundStyle(Theme.Colors.fg)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }

            // Clipped HERE, at the measured height, not inside `textArea`: under an outer
            // `.fixedSize` (the QA exporter) an inner clip took the text's full height and a long
            // answer spilled over the title and the buttons (first result-panel-long frame).
            textArea
                .frame(width: textWidth, height: Self.textHeight(text, width: textWidth), alignment: .top)
                .clipped()

            HStack(spacing: Theme.Space.s) {
                Spacer(minLength: 0)
                // Esc is the same as "Close". The default action (Return) is deliberately NOT bound
                // to "Insert": the panel takes the keyboard, and a Return typed out of habit would
                // replace the user's text.
                Button("common.close".loc, action: onClose)
                    .buttonStyle(KeylySecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("module.result.copy".loc, action: onCopy)
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("module.result.insert".loc, action: onInsert)
                    .buttonStyle(KeylyPrimaryButtonStyle())
                    .accessibilityHint("resultPanel.insert.hint".loc)
            }
        }
        .padding(Theme.Space.l)
        .frame(width: Self.width, alignment: .leading)
        .keylyOverlayPlate()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("resultPanel.label".loc(title))
    }

    @ViewBuilder
    private var textArea: some View {
        let answer = Text(text)
            .font(Theme.Typography.body)
            .foregroundStyle(Theme.Colors.fg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        if snapshot {
            // The live panel shows the band only while text continues below — a long answer is
            // clipped here at the same height, so the frame draws it too: without it the frame
            // showed 7 of 14 paragraphs as if the answer ended there.
            answer
                .frame(height: Self.textHeight(text, width: textWidth), alignment: .top)
                .clipped()
                .overlay(alignment: .bottom) {
                    if Self.overflows(text, width: textWidth) {
                        EdgeFadeBand(color: Theme.Elevation.fill, height: Self.edgeFade, edge: .bottom)
                    }
                }
        } else {
            // No scroll bar: `.automatic` showed one only while scrolling, so a long answer
            // looked complete at rest. The edge fade says the text continues, and only while it does.
            ScrollView(.vertical) {
                answer.textSelection(.enabled)
            }
            .scrollIndicators(.hidden)
            .contentEdgeFade(color: Theme.Elevation.fill, fade: Self.edgeFade)
        }
    }

    /// Height of the text area, measured, not left to `ScrollView`: a scroll view takes whatever
    /// height it is offered, and the panel would be either a tall empty slab for a short answer or
    /// a slit for a long one.
    static func textHeight(_ text: String, width: CGFloat) -> CGFloat {
        min(max(naturalTextHeight(text, width: width), font.pointSize + 4), maxTextHeight)
    }

    /// Whether the answer is taller than the panel shows — then the text scrolls.
    static func overflows(_ text: String, width: CGFloat) -> Bool {
        naturalTextHeight(text, width: width) > maxTextHeight
    }

    private static func naturalTextHeight(_ text: String, width: CGFloat) -> CGFloat {
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font])
        return ceil(bounds.height) + 2
    }
}
