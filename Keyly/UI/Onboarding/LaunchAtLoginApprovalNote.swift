import SwiftUI

/// Under a "launch at login" switch while macOS waits for the person to allow the login item: where
/// to allow it, and a button that opens that pane. The guide's switch and the Settings switch show
/// the same line.
struct LaunchAtLoginApprovalNote: View {
    /// `keyly.<screen>.launchAtLogin.open`.
    let buttonID: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text("launchAtLogin.needsApproval".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.warning)
                .fixedSize(horizontal: false, vertical: true)
            Button("common.open".loc) { LaunchAtLogin.openLoginItems() }
                .buttonStyle(.keylyPlain)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.accent)
                .help("launchAtLogin.openLoginItems".loc)
                .accessibilityLabel("launchAtLogin.openLoginItems".loc)
                .accessibilityIdentifier(buttonID)
        }
    }
}
