import Foundation

/// Which screens have already shown their "How it works" block.
///
/// The rule: the block is expanded the FIRST time a screen is opened and collapsed every time
/// after, remembered per screen. Always expanded, the three numbered tips made every visit longer
/// by a block that is needed once; always collapsed (as it once was), a newcomer may
/// never notice it. First-visit-only reads the tips to a newcomer and gets out of the way after.
struct HowItWorksMemory {
    static let defaultsKey = "ui.howItWorks.shownScreens"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether the screen has never shown its block yet — then it opens expanded.
    func isFirstVisit(_ screen: String) -> Bool {
        !shown.contains(screen)
    }

    /// Called when the block appears: from now on the screen opens with it collapsed.
    func markShown(_ screen: String) {
        guard isFirstVisit(screen) else { return }
        defaults.set(shown + [screen], forKey: Self.defaultsKey)
    }

    private var shown: [String] {
        defaults.stringArray(forKey: Self.defaultsKey) ?? []
    }
}
