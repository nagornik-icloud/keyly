import SwiftUI
import AppKit

/// Step 3 of the "Voice" screen — the two key rows: RECOGNITION and PROCESSING.
///
/// One "key and model" row used to serve both jobs: the key recognised speech AND processed the
/// transcript. A Claude key can process text but can't recognise speech, so it could not be used
/// in voice at all — so processing got its own key and model.
/// Each row is built from the same parts as every key picker (`PickerField`, `keyMenuSections`,
/// `modelMenu`, `addKeyField`, `keylyInapplicable`) — no new kind of control:
/// - recognition: [key — only providers that recognise speech][recognition model];
/// - processing: [key — "same as recognition", then every provider][processing model].
/// What is live and what is dimmed in each method is `VoiceScreenRules`.
extension OnboardingView {
    /// Why cloud recognition can't run, told apart: no key at all (`noKeys` — the caller's own
    /// wording), only Claude keys (the user HAS a key, it just can't recognise speech), or an
    /// OpenAI/Gemini key that is simply not selected (the selected one was deleted) — "add a key"
    /// would send someone who has one to add another.
    func recognitionKeyReason(noKeys: String) -> String {
        // The Keychain hasn't answered yet: the list is empty because it is not read, not because
        // there are no keys (`APIKeyStore.keysLoading`).
        if apiKeyStore.keysLoading { return "keys.picker.loading".loc }
        if apiKeyStore.hasOnlyNonTranscribingKeys { return "voice.mode.needsTranscribingKey".loc }
        if apiKeyStore.hasTranscribingKey { return "voice.mode.keyNotSelected".loc }
        return noKeys
    }


    /// Anchor of step 3 «Keys». `KEYLY_QA_SCROLL=keys` scrolls the voice screen to it, so both rows
    /// fit one frame; it is also where a key problem is fixed (the key rows live nowhere else).
    static let voiceKeysAnchor = "voice.keys"

    // MARK: - Recognition

    func recognitionKeyRow(mode: VoiceRecognitionMode) -> some View {
        let selection = apiKeyStore.currentSelection(for: .voiceToText)
        let current = apiKeyStore.entry(for: selection)
        // In "Local model" the key recognises nothing — the row stays in place (the screen doesn't
        // jump between methods) but is dimmed with the reason. Without the model too: speech never
        // goes out on this key in that method.
        let rule = VoiceScreenRules.recognitionRow(mode: mode)
        let notNeeded = rule != .live

        // No key that can recognise speech at all: the model picker would offer models of a key
        // that doesn't exist. Its place goes to the one thing that unblocks the row — adding a
        // key — at field height, instead of a yellow label in the header that repeated the reasons
        // under the cloud cards word for word.
        let needsRecognitionKey = current == nil && !notNeeded && !apiKeyStore.hasTranscribingKey
            && !apiKeyStore.keysLoading

        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            VoiceGroupLabel(text: "voice.recognitionKey.title".loc)
            HStack(alignment: .top, spacing: Theme.Space.s) {
                Menu {
                    // Only providers that can recognise speech: a Claude key here would be a
                    // promise of dictation that ends with the recording lost. In "Type while
                    // speaking" — OpenAI only: it alone streams.
                    keyMenuSections(providers: VoiceScreenRules.recognitionProviders(mode: mode),
                                    context: .voiceToText,
                                    isChecked: { selection.provider == $0.provider && selection.keyId == $0.id })
                } label: {
                    PickerField(field: "a11y.picker.recognitionKey".loc,
                                text: keyFieldText(current),
                                subtitle: current == nil ? nil : selection.provider.title,
                                isPlaceholder: current == nil)
                }
                .buttonStyle(.plain)
                .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
                .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)

                Group {
                    if needsRecognitionKey {
                        addKeyField(text: "voice.recognitionKey.addTranscribing".loc) {
                            openAddKeySheet(provider: .openai, context: .voiceToText)
                        }
                    } else {
                        // A key that can recognise exists but none is chosen (the chosen one was
                        // deleted): the model and its price belong to no key yet, so the picker is
                        // dimmed until the key on the left is picked.
                        recognitionModelPicker(provider: selection.provider, live: mode == .cloudLive)
                            .disabled(current == nil)
                            .opacity(current == nil && !notNeeded ? 0.4 : 1)
                    }
                }
                .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)
            }
            // Someone with only a Claude key HAS a key and still can't dictate in the cloud: the
            // one line says why, and names the way that needs no key at all.
            if needsRecognitionKey && apiKeyStore.hasOnlyNonTranscribingKeys {
                Text("voice.recognitionKey.claudeCantRecognise".loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .keylyInapplicable(when: notNeeded, reason: Self.reason(of: rule))
        .onAppear {
            normalizeModelSelectionIfNeeded(context: .voiceToText, provider: selection.provider)
        }
        .onChange(of: selection.provider) { _, newProvider in
            normalizeModelSelectionIfNeeded(context: .voiceToText, provider: newProvider)
        }
    }

    /// The localized reason of a dimmed row; empty for a live one (not shown then).
    private static func reason(of row: VoiceScreenRules.Row) -> String {
        if case .dimmed(let key) = row { return key.loc }
        return ""
    }

    /// The recognition model for the selected provider.
    ///
    /// OpenAI recognises with a transcription model from its own catalog. Gemini recognises with
    /// the model of the voice selection — and that model used to be changed only by the processing
    /// picker; once processing got its own model, the Gemini recognition model would have had no
    /// control at all and frozen on its old value. So for Gemini this picker writes it.
    @ViewBuilder
    private func recognitionModelPicker(provider: APIProvider, live: Bool) -> some View {
        switch provider {
        case .gemini:
            let model = apiKeyStore.model(for: .voiceToText)
            // Per MINUTE, like the OpenAI transcription menu: recognition is billed by audio length.
            modelMenu(field: "a11y.picker.recognitionModel".loc,
                      options: modelOptions(for: .gemini, context: .voiceToText, current: model),
                      current: model, unit: .perMinute) {
                apiKeyStore.updateModel(for: .voiceToText, model: $0)
            }
        case .openai, .anthropic:
            // `.anthropic` never stands here (the recognition barrier reads it as "no key", which
            // is an OpenAI-shaped empty selection) — it shares the OpenAI branch only so the
            // compiler checks this switch when a provider is added.
            openAITranscriptionMenu(live: live)
        }
    }

    /// Transcription model choice. Separate from the text processing model: they are different
    /// models, and a shared picker had already led to transcripts being sent as a chat request.
    ///
    /// What is offered and what recognises comes from ONE rule (`RecognitionModelPlan`). In "Type
    /// while speaking" only the streaming model types as the person speaks; it used to offer the
    /// file models with their prices while the stream always went with another one, priced nowhere.
    /// With a single model there is nothing to choose: the field names the model that really works,
    /// with its real price, in normal colours and without a menu, and says why there is no choice.
    /// It used to be dimmed like an inapplicable setting — but this model DOES recognise, and its
    /// name and price read at 1.7:1 and 1.2:1 contrast (measured 13.12.2026).
    @ViewBuilder
    private func openAITranscriptionMenu(live: Bool) -> some View {
        let plan = TranscriptionModelCatalog.plan(for: live ? .cloudLive : .cloudBatch)
        let shown = plan.inUse
        // Per MINUTE, not per call: transcription is billed by audio length.
        let price = ModelPricing.perMinute(for: shown).map { "pricing.perMinute".loc($0) }
        if plan.isChoosable {
            Menu {
                ForEach(plan.offered, id: \.self) { option in
                    // Price per MINUTE of audio — in the menu too, not only for the selected one.
                    MenuCheckItem(title: ModelPricing.perMinute(for: option).map { "\(option)   ≈ \($0)" } ?? option,
                                  isOn: option == shown) {
                        UserDefaults.standard.set(option, forKey: SettingsKeys.voiceTranscriptionModel)
                    }
                }
            } label: {
                PickerField(field: "a11y.picker.recognitionModel".loc, text: shown, subtitle: price)
            }
            .buttonStyle(.plain)
            .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
        } else {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                PickerField(field: "a11y.picker.recognitionModel".loc, text: shown, subtitle: price,
                            isReadOnly: true)
                // The reason is per method: "Insert all at once" has one model too since 13.12.2026
                // (gpt-transcribe).
                Text((live ? "voice.model.onlyOne" : "voice.model.onlyOneFile").loc)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Processing

    /// `level` comes from the screen's own reader of the setting: this row is built by the window,
    /// which doesn't watch the processing level, and dimming on "As spoken" must follow a click on
    /// the segment at once.
    func processingKeyRow(mode: VoiceRecognitionMode, level: TextPolishLevel) -> some View {
        let selection = apiKeyStore.currentSelection(for: .textPolish)
        let current = apiKeyStore.entry(for: selection)
        let inherits = apiKeyStore.textPolishInheritsKey
        let showsInherit = VoiceScreenRules.processingOffersInherit(mode: mode)
        let model = apiKeyStore.model(for: .textPolish)
        let options = modelOptions(for: selection.provider, context: .textPolish, current: model)
        let rule = VoiceScreenRules.processingRow(level: level, hasProcessingKey: current != nil)

        let fieldText: String
        let fieldSubtitle: String?
        if let current {
            if inherits && showsInherit {
                // The key's NAME only, no provider: the provider already stands in the recognition
                // row right above, and "Same as recognition" + name + provider cut a long key name
                // ("Work — company account" ran into the chevron).
                fieldText = "voice.processingKey.sameAsRecognition".loc
                fieldSubtitle = current.name
            } else {
                fieldText = current.name
                fieldSubtitle = current.provider.title
            }
        } else {
            fieldText = keyFieldText(nil)
            fieldSubtitle = nil
        }

        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            VoiceGroupLabel(text: "voice.processingKey.title".loc)
            HStack(alignment: .top, spacing: Theme.Space.s) {
                Menu {
                    if showsInherit {
                        // The ONLY caller of `resetTextPolishToRecognition`: it drops processing's
                        // own key — processing may run on a Claude key of its own, and no
                        // other control may wipe that.
                        MenuCheckItem(title: "voice.processingKey.sameAsRecognition".loc, isOn: inherits) {
                            apiKeyStore.resetTextPolishToRecognition()
                        }
                        Divider()
                    }
                    // Every provider, Claude included: processing is text, any of them can do it.
                    keyMenuSections(providers: APIProvider.allCases, context: .textPolish,
                                    isChecked: { key in
                                        (!inherits || !showsInherit) && current?.id == key.id
                                    })
                } label: {
                    PickerField(field: "a11y.picker.processingKey".loc, text: fieldText,
                                subtitle: fieldSubtitle, isPlaceholder: current == nil)
                }
                .buttonStyle(.plain)
                .keylyFocusRing(RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous))
                .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)

                Group {
                    if current == nil && !apiKeyStore.hasAnyKey && !apiKeyStore.keysLoading {
                        // No key at all: the model picker would price a key that doesn't exist. Its
                        // place goes to adding one — the same field the recognition row has, instead
                        // of a yellow "add a key" in the header that shouted on the default screen,
                        // where "As spoken" needs no key at all.
                        addKeyField(text: "keys.picker.add".loc) {
                            openAddKeySheet(provider: selection.provider, context: .textPolish)
                        }
                    } else {
                        // Changing only the model keeps "same as recognition": the key still follows
                        // recognition (`APIKeySelectionRules.polishSelectionAfterModelChange`).
                        modelMenu(field: "a11y.picker.processingModel".loc, options: options, current: model) {
                            apiKeyStore.updateModel(for: .textPolish, model: $0)
                        }
                        .disabled(current == nil)
                        .opacity(current == nil ? 0.4 : 1)
                    }
                }
                .frame(minWidth: Theme.Size.picker, maxWidth: .infinity)
            }
        }
        .keylyInapplicable(when: rule != .live, reason: Self.reason(of: rule))
        .onAppear {
            normalizeModelSelectionIfNeeded(context: .textPolish, provider: selection.provider)
        }
        .onChange(of: selection.provider) { _, newProvider in
            normalizeModelSelectionIfNeeded(context: .textPolish, provider: newProvider)
        }
    }

    /// Names the processing provider when it differs from the recognition one: one dictation then
    /// goes to TWO providers — audio to one, text to the other — and is billed by both. "Where does
    /// my text go?" is exactly the question the screen failed to answer before.
    func processingRouteNote(mode: VoiceRecognitionMode) -> String? {
        guard VoiceScreenRules.processingOffersInherit(mode: mode),
              let polish = apiKeyStore.entry(for: apiKeyStore.currentSelection(for: .textPolish)),
              let recognition = apiKeyStore.entry(for: apiKeyStore.currentSelection(for: .voiceToText)),
              polish.provider != recognition.provider else { return nil }
        return "voice.processingKey.route".loc(polish.provider.title, polish.name)
    }

    /// Whether voice processing has a key to work with.
    var processingHasKey: Bool {
        apiKeyStore.entry(for: apiKeyStore.currentSelection(for: .textPolish)) != nil
    }
}
