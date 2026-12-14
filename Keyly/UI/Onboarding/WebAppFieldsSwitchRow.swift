import SwiftUI

/// Settings → Advanced: "Text field in Chrome, Slack, Figma" (`AXTreeWakeSetting`).
///
/// The caption names both sides, because the switch is a trade: the gain (layout switch and typo
/// fix find the field in these apps) and the price (those apps may slow down on heavy pages). A
/// switch with only the gain gives no reason to ever turn it off; with only the price, no reason
/// to keep it.
///
/// A standalone view so the QA gallery renders the same row the screen shows.
struct WebAppFieldsSwitchRow: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack {
                Text("settings.webAppFields".loc)
                    .foregroundStyle(Theme.Colors.fg)
                Spacer(minLength: Theme.Space.m)
                // `KeylyToggleStyle` draws the label itself and ignores `.labelsHidden()`: a titled
                // toggle repeated the row's title next to the switch. The title stays for VoiceOver.
                Toggle("", isOn: $isOn)
                    .toggleStyle(KeylyToggleStyle())
                    .accessibilityLabel("settings.webAppFields".loc)
            }
            Text("settings.webAppFields.hint".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
