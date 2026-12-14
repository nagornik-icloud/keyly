import SwiftUI

/// "How it works" at the bottom of a feature screen: numbered tips under the product's ONE
/// expandable header (`keylyDisclosureHeader`).
///
/// It used to be a header of its own: a chevron of another colour with no column, the caption
/// 4pt left of "Microphone, indicator, language" on the same screen, a lower row that had to be
/// hit more precisely. Two expandable headers on one screen
/// that open differently read as two different controls.
///
/// Expanded on the first visit to a screen, collapsed after (`HowItWorksMemory`).
struct KeylyHowItWorks: View {
    /// Stable id of the screen the block lives on — what the memory is kept by.
    let screen: String
    let tips: [String]

    var body: some View {
        HowItWorksBlock(tips: tips, expanded: Self.startsExpanded(screen))
            // A new identity per screen: screens built from one skeleton put this block at the
            // same place in the view tree, and without the id the expanded state of one screen
            // would carry over to the next one opened.
            .id(screen)
            .onAppear { Self.remember(screen) }
    }

    private static func startsExpanded(_ screen: String) -> Bool {
        #if DEBUG
        // Capture runs neither read nor write the memory: each run is a separate process over the
        // same Debug domain, and a frame must not depend on which screens the previous run opened.
        // Expanded by default, as a first visit sees it; `KEYLY_QA_TIPS=collapsed` for the rest.
        if DemoContent.isActive {
            return ProcessInfo.processInfo.environment["KEYLY_QA_TIPS"] != "collapsed"
        }
        #endif
        return HowItWorksMemory().isFirstVisit(screen)
    }

    private static func remember(_ screen: String) {
        #if DEBUG
        if DemoContent.isActive { return }
        #endif
        HowItWorksMemory().markShown(screen)
    }
}

/// The block itself with a given starting state — what the screen shows and the QA catalog renders.
struct HowItWorksBlock: View {
    let tips: [String]
    @State private var isExpanded: Bool

    init(tips: [String], expanded: Bool) {
        self.tips = tips
        _isExpanded = State(initialValue: expanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            keylyDisclosureHeader(title: "module.howItWorks".loc, isExpanded: $isExpanded)
            if isExpanded {
                // Numbering is calm monochrome, no accent fill: the accent stays rare.
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(Array(tips.enumerated()), id: \.offset) { index, tip in
                        HStack(alignment: .top, spacing: Theme.Space.m) {
                            Text("\(index + 1)")
                                .font(Theme.Typography.mono(11, .semibold))
                                .foregroundStyle(Theme.Colors.fgDim)
                                .frame(width: 20, height: 20)
                                .background(Theme.Colors.surfaceHover, in: Circle())
                            Text(tip)
                                .font(Theme.Typography.body)
                                .foregroundStyle(Theme.Colors.fgMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
