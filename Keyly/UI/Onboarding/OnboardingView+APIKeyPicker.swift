import SwiftUI
import AppKit

extension OnboardingView {
    /// "Key and model" row of the typo and custom module screens.
    ///
    /// The voice screen has its own two rows (recognition and processing,
    /// `OnboardingView+VoiceKeyRows`): one shared picker for both jobs is exactly what kept a Claude
    /// key out of voice — Claude can process text but can't recognise speech.
    func apiKeyPicker(context: APIKeyContext, title: String) -> some View {
        let selection = apiKeyStore.currentSelection(for: context)
        let current = apiKeyStore.entry(for: selection)
        let subtitle = selection.provider.title
        let model = apiKeyStore.model(for: context)
        let availableModels = modelOptions(for: selection.provider, context: context, current: model)

        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                SectionLabel(text: title)
                // Not while the Keychain is read: "no key" would be a guess about keys not loaded yet.
                if current == nil && !apiKeyStore.keysLoading {
                    // An empty picker is not a dead end. Previously a user without keys saw
                    // "Not selected" and "no key" and had to guess to open the menu to find
                    // "Add" there. The feature looked broken rather than unconfigured. Now the
                    // action is right in the row.
                    addKeyLink(provider: selection.provider, context: context)
                }
            }
            // TOP alignment: the caption under the model picker makes its column taller, and
            // with centering the key picker slid down — two adjacent controls of one row
            // sat at different heights.
            HStack(alignment: .top, spacing: Theme.Space.s) {
                Menu {
                    keyMenuSections(providers: APIProvider.allCases, context: context,
                                    isChecked: { selection.provider == $0.provider && selection.keyId == $0.id })
                } label: {
                    // VoiceOver names differ for the key and the model of one row: with the shared
                    // section title both read the same, and only the value told them apart.
                    PickerField(field: "a11y.picker.key".loc,
                                text: keyFieldText(current),
                                subtitle: current == nil ? nil : subtitle,
                                isPlaceholder: current == nil)
                }
                .buttonStyle(.plain)
                .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
                // Width by TOKEN, like all pickers. This one had no limit of its own — it took
                // whatever was left of the row and measured 155pt versus 200 for its neighbor.
                // Two adjacent pickers of the same kind differing by 45pt is the most visible
                // vertical misalignment on the screen.
                .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)

                if availableModels.count > 1 {
                    modelMenu(field: "a11y.picker.model".loc, options: availableModels, current: model) {
                        apiKeyStore.updateModel(for: context, model: $0)
                        recheckAfterModelChange(keyId: current?.id)
                    }
                    .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)
                }
            }
            // The key check found THIS model unavailable to THIS key: said where it is fixed, not
            // only as "wrong model" on the key list, which doesn't say which module to open.
            if let current, keyBadModels[current.id]?.contains(model) == true {
                Text("keys.picker.badModel".loc(model))
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            normalizeModelSelectionIfNeeded(context: context, provider: selection.provider)
        }
        .onChange(of: selection.provider) { _, newProvider in
            normalizeModelSelectionIfNeeded(context: context, provider: newProvider)
        }
    }

    /// The key menu body: a section per provider with its keys and "+ Add key". Shared by every
    /// key picker, so a provider added to `APIProvider` appears in all of them at once.
    @ViewBuilder
    func keyMenuSections(providers: [APIProvider], context: APIKeyContext,
                         isChecked: @escaping (APIKeyEntry) -> Bool) -> some View {
        ForEach(providers, id: \.self) { provider in
            Section(provider.title) {
                ForEach(apiKeyStore.availableKeys(for: provider)) { key in
                    MenuCheckItem(title: key.name, isOn: isChecked(key)) {
                        let sel = APIKeySelection(provider: provider, keyId: key.id,
                                                  model: key.model ?? defaultModel(for: provider))
                        apiKeyStore.select(context: context, selection: sel)
                    }
                }
                Button {
                    openAddKeySheet(provider: provider, context: context)
                } label: {
                    Label("keys.picker.add".loc, systemImage: "plus")
                }
            }
        }
    }

    /// What a key field shows: the key's name, "Reading keys…" while the Keychain hasn't answered
    /// (the list is unknown, not empty), or "Not selected".
    func keyFieldText(_ current: APIKeyEntry?) -> String {
        if let current { return current.name }
        return (apiKeyStore.keysLoading ? "keys.picker.loading" : "keys.picker.notSelected").loc
    }

    /// Yellow "add a key" / "not selected" action next to a row title.
    func addKeyLink(provider: APIProvider, context: APIKeyContext) -> some View {
        Button {
            openAddKeySheet(provider: provider, context: context)
        } label: {
            Text(apiKeyStore.hasAnyKey ? "keys.picker.none".loc : "keys.picker.addFirst".loc)
                .font(Theme.Typography.mono(10))
                .foregroundStyle(Theme.Colors.warning)
        }
        .buttonStyle(.keylyPlain)
        .help("keys.picker.required".loc)
    }

    /// A model dropdown with the price next to each name.
    ///
    /// `unit` is what the job is billed by: speech recognition — per minute of audio, text — per
    /// call. The unit belongs to the PICKER, not to the model: the same Gemini model stands in the
    /// recognition picker and in the processing one, and a per-call figure under recognition would
    /// price a job that is billed by audio length.
    func modelMenu(field: String, options: [String], current: String,
                   unit: ModelPricing.Unit = .perCall,
                   pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                MenuCheckItem(title: modelMenuTitle(option, unit: unit), isOn: option == current) {
                    pick(option)
                }
            }
        } label: {
            PickerField(field: field, text: current,
                        subtitle: unit.price(for: current).map { priceCaption($0, unit: unit) })
        }
        .buttonStyle(.plain)
        .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
    }

    /// Menu item title: model name plus price, if known.
    ///
    /// The price used to appear ONLY next to the selected model — i.e. exactly when the
    /// choice was already made, while at the moment of choosing there was nothing to compare.
    /// Ten slugs differing in price more than tenfold, with no hint at all. Models without
    /// a known price keep a bare name — making one up is not allowed.
    func modelMenuTitle(_ model: String, unit: ModelPricing.Unit) -> String {
        guard let usd = unit.price(for: model) else { return model }
        switch unit {
        // A bare "≈ $0.001" next to a text model left the unit to guess — and the add-key sheet
        // priced the same number "per page of text". The unit is named here too.
        case .perCall:   return "\(model)   \(priceCaption(usd, unit: unit))"
        case .perMinute: return "\(model)   ≈ \(usd)"
        }
    }

    /// "≈ $X per page of text" or "≈ $X/min" under the selected model. The catalog keys live here,
    /// not in `ModelPricing`: that type is in the test package, where `.loc` isn't available.
    func priceCaption(_ usd: String, unit: ModelPricing.Unit) -> String {
        switch unit {
        case .perCall: return "pricing.perCall".loc(usd)
        case .perMinute: return "pricing.perMinute".loc(usd)
        }
    }

    /// "Add a key" in the place of a picker, at the same height and shape: a row that can't work
    /// without a key shows the way out where the missing choice would be, not as a footnote.
    func addKeyField(text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                Text(text)
                    .font(Theme.Typography.bodyEmphasis)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.Colors.fg)
            .padding(.horizontal, Theme.Space.m)
            .frame(height: Theme.Size.control)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .fill(Theme.Colors.surfaceHover)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .stroke(Theme.Colors.border, lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
    }
}
