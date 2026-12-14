import SwiftUI

/// The closed look of a dropdown field — key, model — used as the label of a `Menu`.
///
/// It is also ONE accessibility element "field: value" (`keylyPickerAccessibility`), so every
/// picker built from it is read by VoiceOver as one menu button.
struct PickerField: View {
    /// What the field is — the caption a sighted user sees above it. VoiceOver reads it as the name.
    let field: String
    let text: String
    var subtitle: String?
    var isPlaceholder = false
    /// One value, nothing to choose: no chevron, so the field doesn't promise a menu.
    var isReadOnly = false

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(Theme.Typography.bodyEmphasis)
                .foregroundStyle(isPlaceholder ? Theme.Colors.fgDim : Theme.Colors.fg)
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.Typography.mono(10))
                    .foregroundStyle(Theme.Colors.fgDim)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if !isReadOnly {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.Colors.fgDim)
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(height: Theme.Size.control)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(Theme.Colors.surfaceHover)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .stroke(Theme.Colors.border, lineWidth: 1)
        )
        .keylyPickerAccessibility(field: field, value: Self.spokenValue(text: text, subtitle: subtitle))
    }

    /// What VoiceOver reads after the field name: the value and its subtitle (provider, price).
    static func spokenValue(text: String, subtitle: String?) -> String {
        guard let subtitle, !subtitle.isEmpty else { return text }
        return "\(text), \(subtitle)"
    }
}

/// A dropdown choice of one value from a list: ONE look and ONE width for every such picker.
///
/// The product had grown four dropdown looks: the system `Picker` with up-down arrows for the
/// layout pair, `PickerField` for key and model, a shorter home-made button for the interface
/// language, and a bare text menu. The system one is a light control in a dark window, and the
/// four did not read as the same control. The width is the product's one picker width
/// (`Theme.Size.picker`), so stacked pickers line up.
struct KeylyMenuPicker<Value: Hashable>: View {
    /// What the picker chooses — VoiceOver reads it as the name (the caption sits next to it).
    let field: String
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    var body: some View {
        Menu {
            ForEach(options, id: \.value) { option in
                MenuCheckItem(title: option.title, isOn: option.value == selection) {
                    selection = option.value
                }
            }
        } label: {
            PickerField(field: field, text: options.first { $0.value == selection }?.title ?? "")
        }
        .buttonStyle(.plain)
        .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
        .frame(width: Theme.Size.picker)
    }
}

extension View {
    /// Folds the LABEL of a dropdown `Menu` into one accessibility element "field: value".
    ///
    /// The label of a `Menu` styled `.plain` is not flattened into the menu button: every `Text`
    /// and `Image` in it goes out as a separate menu button. VoiceOver read one key picker as three
    /// buttons — "Personal", "OpenAI" and "Go Down" (the chevron) — none of which said what the
    /// field is (AX dump of a test window, macOS 27).
    ///
    /// Apply it to the label, not to the `Menu`: put on the menu, `.accessibilityElement(children:
    /// .ignore)` turned it into an element with no role and no press action, and a bare
    /// `.accessibilityLabel` was copied onto all three buttons. On the label it leaves one menu
    /// button with AXPress / AXShowMenu; the items of the opened menu are not affected.
    func keylyPickerAccessibility(field: String, value: String) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(field)
            .accessibilityValue(value)
    }
}
