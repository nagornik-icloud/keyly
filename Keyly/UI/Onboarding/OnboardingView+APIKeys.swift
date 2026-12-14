import SwiftUI
import AppKit

/// Wording of a key check failure. The reasons themselves and how an error maps to one live in
/// `KeyCheck.swift`, which the test package links.
extension KeyFailure {
    var short: String {
        switch self {
        case .rejected:  return "keys.status.rejected".loc
        case .quota:     return "keys.status.quota".loc
        case .provider:  return "keys.status.provider".loc
        case .offline:   return "keys.status.offline".loc
        case .badModel:  return "keys.status.badModel".loc
        case .noModelAccess: return "keys.status.noModelAccess".loc
        case .noCredit:  return "keys.status.noCredit".loc
        case .billing:   return "keys.status.billing".loc
        case .spendLimit: return "keys.status.spendLimit".loc
        case .tierCap:   return "keys.status.tierCap".loc
        case .unknown:   return "keys.status.unknown".loc
        case .badFormat: return "keys.status.badFormat".loc
        }
    }

    var full: String {
        switch self {
        case .rejected:  return "keys.status.rejected.hint".loc
        case .quota:     return "keys.status.quota.hint".loc
        case .provider:  return "keys.status.provider.hint".loc
        case .offline:   return "keys.status.offline.hint".loc
        case .badModel:  return "keys.status.badModel.hint".loc
        case .noModelAccess: return "keys.status.noModelAccess.hint".loc
        case .noCredit:  return "keys.status.noCredit.hint".loc
        case .billing:   return "keys.status.billing.hint".loc
        case .spendLimit: return "keys.status.spendLimit.hint".loc
        case .tierCap:   return "keys.status.tierCap.hint".loc
        // The provider's response body is NOT shown on screen: it is raw English JSON
        // that tells the user nothing. Details stay in the log, where they are actually read.
        case .unknown: return "keys.status.unknown.hint".loc
        case .badFormat(let key, let argument):
            return argument.isEmpty ? key.loc : key.loc(argument)
        }
    }
}

extension OnboardingView {
    /// The "AI keys" section (`NavItem.keys`). Keys are ADDED here; which key a feature uses is
    /// picked on that feature's screen. So each row says where its key is used — or where it can be
    /// picked — with links to those screens, instead of a "Use for…" menu.
    var apiKeysScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                KeylyScreenHeader(icon: "key", title: "sidebar.keys".loc,
                                  subtitle: "keys.screen.subtitle".loc) {
                    addKeyButton
                }
                .keylyCard()

                APIKeysListCard(
                    keys: apiKeyStore.keys,
                    keysLoading: apiKeyStore.keysLoading,
                    keysUnknown: apiKeyStore.keysUnknown,
                    row: { apiKeyRow($0) },
                    pickPlaces: { key in pickPlaces(for: key).map(placeName) },
                    onOpenPickPlace: { key, index in
                        let places = pickPlaces(for: key)
                        guard places.indices.contains(index) else { return }
                        selection = placeScreen(places[index])
                    })
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .contentEdgeFade()
        // The network check on entering the list. It ran on entering Settings while the list lived
        // there; a verdict a month old must not stand for "the key works today".
        .onAppear { validateAllStoredKeys(forceReset: true) }
        // Opened while the Keychain was still being read: check the keys once they are there.
        .onChange(of: apiKeyStore.keysLoading) { _, loading in
            if !loading { validateAllStoredKeys(forceReset: false) }
        }
    }

    /// The screen's one action. Primary while there is no key yet — then it is the whole point of
    /// the screen; secondary next to a list of keys.
    @ViewBuilder private var addKeyButton: some View {
        let button = Button {
            // The sheet has a provider choice; it opens on a provider with no key yet, since a
            // second provider is the likelier addition than a second key of the same one.
            let provider = APIProvider.allCases.first { p in !apiKeyStore.keys.contains { $0.provider == p } }
            openAddKeySheet(provider: provider ?? .openai, context: nil)
        } label: {
            Label("keys.picker.add".loc, systemImage: "plus")
        }
        // Saving waits for the Keychain read anyway (`APIKeyAddFlowSheet`); a sheet that won't
        // close would only puzzle. The list says what is going on.
        .disabled(apiKeyStore.keysLoading)
        .accessibilityIdentifier("keyly.keys.add")
        if apiKeyStore.keys.isEmpty && !apiKeyStore.keysUnknown {
            button.buttonStyle(KeylyPrimaryButtonStyle())
        } else {
            button.buttonStyle(KeylySecondaryButtonStyle())
        }
    }

    /// One saved key entry: name, tail, check status and actions, and under it where the key is
    /// used — each name opening that screen — or, used nowhere, where it can be picked.
    func apiKeyRow(_ key: APIKeyEntry) -> some View {
        let uses = apiKeyStore.uses(of: key.id, customModuleIds: customModules.map(\.id))
        let places = pickPlaces(for: key)
        // Where this key's unavailable model is picked: named in the row, and "Open the module"
        // leads to the first of them rather than to whichever module comes first.
        let wrongModelUses = KeyCheck.affected(uses: keyModelUses(), keyId: key.id, provider: key.provider,
                                               badModels: keyBadModels[key.id] ?? [])
        return APIKeyRowView(
            name: Binding(
                get: { key.name },
                set: { apiKeyStore.updateKey(id: key.id, name: $0, value: key.value, model: key.model) }
            ),
            keyValue: Binding(
                get: { key.value },
                set: { apiKeyStore.updateKey(id: key.id, name: key.name, value: $0, model: key.model) }
            ),
            validation: validationStatus[key.id] ?? .unknown,
            keyId: key.id,
            onValidate: { validateKey(entry: key) },
            onDelete: { confirmDeleteKey(id: key.id, name: key.name) },
            badModelIn: wrongModelUses.map { consumerName(for: $0.context) },
            onOpenModuleForModel: {
                // The module whose model is unavailable — that is where the model picker is.
                if let first = wrongModelUses.first, let screen = featureScreen(for: first.context) {
                    selection = screen
                    return
                }
                // Otherwise the FIRST consumer of the key; no consumers — "Voice" as the most common case.
                selection = uses.first.map(useScreen) ?? .module(.voiceToText)
            },
            onRotate: { rotatingKeyId = key.id; rotatedValue = "" },
            usedIn: uses.map(useName),
            // Clicking a name opens the screen where that feature's key is picked.
            onOpenConsumer: { index in
                guard uses.indices.contains(index) else { return }
                selection = useScreen(uses[index])
            },
            pickPlaces: places.map(placeName),
            onOpenPickPlace: { index in
                guard places.indices.contains(index) else { return }
                selection = placeScreen(places[index])
            }
        )
    }

    /// A use as the key list names it. Voice is split only when recognition and processing are on
    /// different keys; otherwise it is just "Voice".
    func useName(_ use: APIKeyUsage.Use) -> String {
        switch use {
        case .errorFix:             return "module.errorFix.title".loc
        case .voice(.both):         return "module.voiceToText.title".loc
        case .voice(.recognition):  return "keys.use.voiceRecognition".loc
        case .voice(.processing):   return "keys.use.voiceProcessing".loc
        case .customModule(let id):
            return customModules.first { $0.id == id }?.name ?? "modules.custom.new.name".loc
        }
    }

    /// The screen where that use's key is picked.
    func useScreen(_ use: APIKeyUsage.Use) -> NavItem {
        featureScreen(for: use.context) ?? .commands
    }

    /// Where a key that is used nowhere can be picked: its provider decides (Claude — processing only).
    func pickPlaces(for key: APIKeyEntry) -> [APIKeyUsage.Place] {
        APIKeyUsage.pickPlaces(canRecognise: key.provider.canTranscribe)
    }

    func placeName(_ place: APIKeyUsage.Place) -> String {
        switch place {
        case .errorFix:           return "module.errorFix.title".loc
        case .voice(.processing): return "keys.use.voiceProcessing".loc
        case .voice:              return "module.voiceToText.title".loc
        case .customCommands:     return "sidebar.commands".loc
        }
    }

    func placeScreen(_ place: APIKeyUsage.Place) -> NavItem {
        switch place {
        case .errorFix:       return featureScreen(for: .errorFix) ?? .module(.errorFix)
        case .voice:          return featureScreen(for: .voiceToText) ?? .module(.voiceToText)
        case .customCommands: return .commands
        }
    }

    /// Sheet for replacing a key's VALUE. Only the value: id, name and all module references
    /// stay the same. There used to be no rotation at all, and an expired key had to be deleted
    /// and re-added — which silently reset the selection in every module that referenced it.
    var rotateKeySheet: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text("keys.rotate.title".loc)
                .font(Theme.Typography.title())
                .foregroundStyle(Theme.Colors.fg)
            if let id = rotatingKeyId, let key = apiKeyStore.keys.first(where: { $0.id == id }) {
                Text("keys.rotate.body".loc(key.name, key.provider.title))
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
                SecureField(keylyPlaceholder: "keys.rotate.field".loc, text: $rotatedValue)
                    .textFieldStyle(KeylyTextFieldStyle())
                if let problem = APIKeyAddSheetView.foreignKeyProblem(rotatedValue, provider: key.provider) {
                    Text(problem)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button("common.cancel".loc) { rotatingKeyId = nil }
                    .buttonStyle(KeylySecondaryButtonStyle())
                Button("common.replace".loc) {
                    if let id = rotatingKeyId, let key = apiKeyStore.keys.first(where: { $0.id == id }) {
                        apiKeyStore.updateKey(id: id, name: key.name,
                                              value: rotatedValue.trimmingCharacters(in: .whitespacesAndNewlines),
                                              model: key.model)
                        // The value changed — the previous verdict no longer applies.
                        // Take the UPDATED entry from the store: a snapshot taken BEFORE the edit used
                        // to be passed here, so the old key was checked instead of the new one.
                        validationStatus[id] = .unknown
                        if let fresh = apiKeyStore.keys.first(where: { $0.id == id }) {
                            validateKey(entry: fresh)
                        }
                    }
                    rotatingKeyId = nil
                }
                .buttonStyle(KeylyPrimaryButtonStyle())
                .disabled(rotatedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || rotatingKeyId.flatMap { id in apiKeyStore.keys.first { $0.id == id } }
                                .flatMap { APIKeyAddSheetView.foreignKeyProblem(rotatedValue, provider: $0.provider) } != nil)
            }
        }
        .padding(Theme.Space.xl)
        .frame(minWidth: 420)
    }

    /// The sheet and the write to the store live in `APIKeyAddFlowSheet` (the guide shows the same
    /// sheet); the window checks the new key and closes the sheet.
    var addKeySheet: some View {
        APIKeyAddFlowSheet(
            provider: newKeyProvider,
            context: newKeyContext,
            onCancel: { showAddKeySheet = false },
            onSaved: { entry in
                validationStatus[entry.id] = .unknown
                showAddKeySheet = false
                validateKey(entry: entry)
            }
        )
    }

    /// The missing-key toast was clicked: open the feature's OWN screen with the key sheet on it,
    /// so after saving the user is already back where the key was needed, with the key in place.
    func consumeAddKeyRequest() {
        guard let context = model.addKeyFor else { return }
        model.addKeyFor = nil
        // Deferred: the same `showOnboarding` call also resets `selectedModule`, whose handler
        // moves the window to Overview; this must land after it. A sheet raised in the same pass
        // that creates the window may also simply not appear.
        DispatchQueue.main.async {
            // A custom module deleted since the toast → the key list, where keys are added.
            let screen = featureScreen(for: context) ?? .keys
            selection = screen
            // After "Save" the person is looking at the rows the new key went into.
            scrollToKeyPlace(of: screen)
            openAddKeySheet(provider: apiKeyStore.currentSelection(for: context).provider, context: context)
        }
    }

    /// An error toast was clicked: open the screen where that feature's key and model are chosen.
    /// The toast used to open Settings as a whole, where neither a model nor a module is fixed.
    func consumeOpenFeatureRequest() {
        guard let context = model.openFeature else { return }
        model.openFeature = nil
        // Deferred for the same reason as `consumeAddKeyRequest`: `showOnboarding` resets
        // `selectedModule`, whose handler moves the window to Overview.
        DispatchQueue.main.async {
            // A custom module deleted since the failure → the key list, where keys are fixed.
            let screen = featureScreen(for: context) ?? .keys
            selection = screen
            // "Voice" is tall: its keys are step 3, below the window edge.
            scrollToKeyPlace(of: screen)
        }
    }

    /// The screen where a feature's key and model are chosen.
    func featureScreen(for context: APIKeyContext) -> NavItem? {
        switch context {
        case .errorFix: return .module(.errorFix)
        case .voiceToText, .textPolish: return .module(.voiceToText)
        case .customModule(let id): return customModules.contains { $0.id == id } ? .custom(id) : nil
        }
    }

    /// The feature's name as the key list shows it under "used in".
    func consumerName(for context: APIKeyContext) -> String {
        switch context {
        case .errorFix:    return "module.errorFix.title".loc
        case .voiceToText: return "module.voiceToText.title".loc
        case .textPolish:  return "keys.consumer.voicePolish".loc
        case .customModule(let id):
            return customModules.first { $0.id == id }?.name ?? "modules.custom.new.name".loc
        }
    }

    /// Every feature that has a key, with the model it actually sends — what "Check" has to try.
    func keyModelUses() -> [KeyCheck.Use] {
        let contexts: [APIKeyContext] = [.errorFix, .voiceToText, .textPolish]
            + customModules.map { .customModule($0.id) }
        return contexts.compactMap { context in
            guard let entry = apiKeyStore.entry(for: apiKeyStore.currentSelection(for: context)) else { return nil }
            var model = apiKeyStore.model(for: context)
            if context == .textPolish {
                // Processing never sends a transcription model: it falls back to the chat default
                // (`TextPolishTarget.forVoice`), so that fallback is what gets checked.
                model = TextPolishModel.resolve(picked: model,
                                                transcriptionModelIDs: Set(TranscriptionModelCatalog.openAIIDs),
                                                fallback: entry.provider.defaultModel)
            }
            return KeyCheck.Use(context: context, keyId: entry.id, model: model)
        }
    }

    /// A model was picked for a feature: if its key was flagged for a wrong model, check it again
    /// right away — the person sees whether the new choice fixed it without hunting for "Check".
    func recheckAfterModelChange(keyId: UUID?) {
        guard let keyId, validationStatus[keyId] == .failure(.badModel),
              let entry = apiKeyStore.keys.first(where: { $0.id == keyId }) else { return }
        validateKey(entry: entry)
    }

    /// Opens the "add key" sheet. `context` — the picker it was opened from: the recognition picker
    /// offers only providers that can recognise speech, the processing picker assigns the new key
    /// to processing; `nil` (keys screen) keeps the old rules.
    /// The sheet starts with empty fields every time: they are its own state (`APIKeyAddFlowSheet`).
    func openAddKeySheet(provider: APIProvider, context: APIKeyContext?) {
        newKeyProvider = provider
        newKeyContext = context
        showAddKeySheet = true
    }

    func confirmDeleteKey(id: UUID, name: String) {
        let alert = NSAlert()
        alert.messageText = "keys.delete.title".loc
        // List of what will stop working. "Cannot be restored" is about the key itself, but the
        // user cares more about which modules go silent. Without names the cost cannot be judged.
        var uses = apiKeyStore.uses(of: id, customModuleIds: customModules.map(\.id))
        // Voice processing that would fall back to the recognition key does NOT stop working — its
        // text goes to another key, maybe another provider. That is said by name instead of being
        // listed among "will stop working" (and instead of rerouting silently).
        var polishMoves: String?
        if case .movesToRecognition(let fallbackId) = apiKeyStore.polishAfterDeleting(keyId: id),
           let fallback = apiKeyStore.keys.first(where: { $0.id == fallbackId }) {
            uses.removeAll { $0 == .voice(.processing) }
            polishMoves = "keys.delete.polishMoves".loc(fallback.name, fallback.provider.title)
        }
        let names = uses.map(useName)
        let base: String
        if !names.isEmpty {
            base = "keys.delete.used".loc(name, names.joined(separator: ", "))
        } else if polishMoves != nil {
            base = "keys.delete.irreversible".loc(name)
        } else {
            base = "keys.delete.unused".loc(name)
        }
        alert.informativeText = [base, polishMoves].compactMap { $0 }.joined(separator: " ")
        // "Cancel" FIRST — it becomes the default button, so Enter cancels rather than
        // deletes. Previously in all three alerts of the app Enter meant "Delete": a habit
        // of clicking through dialogs would cost the user a configured snippet, module
        // or key.
        alert.addButton(withTitle: "common.cancel".loc)
        alert.addButton(withTitle: "common.delete".loc)
        if alert.runModal() == .alertSecondButtonReturn {
            apiKeyStore.deleteKey(id: id)
        }
    }

    func defaultModel(for provider: APIProvider) -> String {
        provider.defaultModel
    }

    func modelOptions(for provider: APIProvider, context: APIKeyContext, current: String? = nil) -> [String] {
        var base: [String]
        switch provider {
        case .openai:
            switch context {
            case .voiceToText, .textPolish:
                // Chat models only. For OpenAI the `.voiceToText` model is what voice processing
                // inherits ("same as recognition"); the transcription model has its own catalog
                // (`TranscriptionModelCatalog`). Offering transcription models here once sent one
                // into the processing chat request: "Processing failed" and no paragraphs.
                fallthrough
            case .errorFix, .customModule:
                // From most capable to lightest. Each one checked with real requests on 13.12.2026
                // (Keyly's typo-fix prompt, Chat Completions): all three take `reasoning_effort:
                // "none"` (`OpenAIModelQuirks`). Removed: gpt-5, gpt-5-mini, gpt-5-nano (OpenAI shut
                // them down on 11.12.2026 — 404), gpt-4.1, gpt-4.1-mini, gpt-4o, gpt-4o-mini (shut
                // down on 14.01.2027) and gpt-5.1 (01.04.2027) — https://developers.openai.com/api/docs/deprecations.
                // A saved choice of any of them reads as the default, see `RetiredModels`.
                base = ["gpt-5.5", "gpt-6.1-terra", "gpt-6-luna"]
            }
        case .gemini:
            // ONE list for recognition and processing, so every model here must take AUDIO.
            // Each id is in the live GET
            // https://generativelanguage.googleapis.com/v1beta/models with `generateContent`, and its
            // page https://ai.google.dev/gemini-api/docs/models/<id> lists Audio among the inputs.
            // Removed: gemini-3-pro-preview (shut down, gone from the list),
            // gemini-3.1-flash (never existed: neither in the list nor in the docs),
            // gemini-3.1-flash-lite-preview (shut down per
            // https://ai.google.dev/gemini-api/docs/deprecations — the list still returns it, so the
            // list alone doesn't prove a model works). It also returns deprecated ids that only
            // route to another model (gemini-2.5-flash → gemini-3.5-flash-lite, gemini-3.7-flash →
            // gemini-3.8-flash): the target is offered, not the old id.
            base = [
                "gemini-flash-latest",
                "gemini-flash-lite-latest",
                // Current stable Flash and Flash-Lite, no shutdown date announced.
                "gemini-3.8-flash",
                "gemini-3.5-flash-lite",
                // gemini-2.5-flash removed: the API returned 404
                // "no longer available to new users" — the model in the list was dead, and
                // whoever picked it hit a rejection with no explanation.
                // 2.5-flash-lite: "Access … requires prior Gemini 2.5 model usage" (deprecations page).
                "gemini-2.5-flash-lite",
                "gemini-3-flash-preview"
            ]
        case .anthropic:
            // Names checked against the live /v1/models list. Fastest and cheapest
            // first: for edits Haiku is the sensible default, the others are seconds slower.
            base = ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5"]
        }
        if let current, !current.isEmpty, !base.contains(current) {
            base.append(current)
        }
        return base
    }

    func normalizeModelSelectionIfNeeded(context: APIKeyContext, provider: APIProvider) {
        // Keys still being read: processing and custom modules read their key as "not there yet",
        // and a model rewritten from that would be written over the person's real choice.
        guard !apiKeyStore.keysLoading else { return }
        let current = apiKeyStore.model(for: context)
        let options = modelOptions(for: provider, context: context, current: nil)
        guard !options.isEmpty else { return }
        guard !options.contains(current) else { return }
        // The replacement is not "first in the list": the list is sorted from most capable,
        // and reasoning models come first — they are seconds slower and more expensive. For
        // polishing transcripts and fixing typos that is the worst possible choice.
        let preferred = provider.defaultModel
        apiKeyStore.updateModel(for: context,
                                model: options.contains(preferred) ? preferred : (options.first ?? preferred))
    }

    func modelBinding(for context: APIKeyContext) -> Binding<String> {
        Binding<String>(
            get: { apiKeyStore.model(for: context) },
            set: { apiKeyStore.updateModel(for: context, model: $0) }
        )
    }

    func syncValidationStatus(resetExisting: Bool = false) {
        let existingIds = Set(apiKeyStore.keys.map { $0.id })
        validationStatus = validationStatus.filter { existingIds.contains($0.key) }
        keyBadModels = keyBadModels.filter { existingIds.contains($0.key) }
        for id in existingIds where resetExisting || validationStatus[id] == nil {
            validationStatus[id] = .unknown
        }
    }

    func validateAllStoredKeys(forceReset: Bool) {
        syncValidationStatus(resetExisting: forceReset)
        for entry in apiKeyStore.keys {
            if forceReset || validationStatus[entry.id] == .unknown {
                validateKey(entry: entry)
            }
        }
    }

    func validateKey(entry: APIKeyEntry) {
        #if DEBUG
        // Demo keys are placeholders: never send them to a provider.
        if DemoContent.isActive {
            validationStatus[entry.id] = .success
            return
        }
        #endif
        // Format BEFORE the network. A truncated tail yields the same 401 as a foreign key,
        // and the user goes off fixing the wrong thing. A request with a known-broken key is pointless.
        // The provider's own format — a switch, not a ternary: `== .openai ? .openai : .gemini`
        // checked every non-OpenAI key against Gemini's "AIza" rule.
        let verdict = APIKeyFormat.check(entry.value, provider: entry.provider.formatKind)
        if APIKeyFormat.blocksNetworkCheck(verdict), let message = APIKeyFormat.messageKey(for: verdict) {
            validationStatus[entry.id] = .failure(.badFormat(message.key, message.argument))
            keyBadModels[entry.id] = nil
            Log.warn(.network, "Ключ отвергнут по формату: \(verdict)")
            return
        }
        // A mismatched prefix does NOT cancel the network check: providers introduce new
        // formats, and declaring a working key invalid costs more than showing an extra hint.
        if case .wrongPrefix = verdict {
            Log.warn(.network, "Префикс ключа непривычен для провайдера — проверяем по сети как обычно")
        }
        // Every model the features send with this key, not the provider default: "ok" must mean
        // the modules will work, and "wrong model" must name the model to change.
        let models = KeyCheck.models(for: entry.id, provider: entry.provider, uses: keyModelUses())
        validationStatus[entry.id] = .checking
        Task {
            var answers: [KeyCheck.Answer] = []
            for model in models {
                do {
                    switch entry.provider {
                    case .openai:    try await validateOpenAIKey(entry, model: model)
                    case .gemini:    try await validateGeminiKey(entry, model: model)
                    case .anthropic: try await validateAnthropicKey(entry, model: model)
                    }
                    answers.append(KeyCheck.Answer(model: model, failure: nil))
                } catch {
                    // Response body goes to the LOG, not the screen: the developer reads it there, while
                    // the user needs a verdict and a next step.
                    Log.warn(.network, "Проверка ключа на модели \(model) не прошла: \(LogSanitizer.sanitize(error.localizedDescription))")
                    let failure = classifyKeyFailure(error)
                    answers.append(KeyCheck.Answer(model: model, failure: failure))
                    // A failure of the key or the account answers for every model — no point asking the rest.
                    if failure != .badModel { break }
                }
            }
            let outcome = KeyCheck.verdict(answers)
            await MainActor.run {
                validationStatus[entry.id] = outcome.state
                keyBadModels[entry.id] = outcome.badModels.isEmpty ? nil : outcome.badModels
                // The check time is stored so that "ok" does not look like an eternal truth:
                // the key may have been revoked yesterday while the mark dates from last month.
                KeyCheckLog.record(keyId: entry.id, at: Date())
            }
        }
    }

    func validateOpenAIKey(_ entry: APIKeyEntry, model modelToUse: String) async throws {
        let url = URL(string: "https://api.openai.com/v1/chat/completions")!
        // max_completion_tokens, NOT max_tokens: reasoning models (gpt-5*) reject
        // max_tokens with 400 unsupported_parameter — otherwise a valid key was marked "Error".
        let body: [String: Any] = [
            "model": modelToUse,
            "messages": [["role": "user", "content": "ping"]],
            "max_completion_tokens": 16
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(entry.value)", forHTTPHeaderField: "Authorization")
        // Shared session with the app's timeout: on the default shared session the key
        // check would hang up to the system ceiling of 60+ seconds with no clear failure.
        let (data, response) = try await LLMSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "OpenAIValidate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: body])
        }
    }

    func validateGeminiKey(_ entry: APIKeyEntry, model modelToUse: String) async throws {
        var request: URLRequest
        do {
            request = try GeminiClient.generateContentRequest(model: modelToUse, apiKey: entry.value)
        } catch {
            throw NSError(domain: "GeminiValidate", code: -1, userInfo: [NSLocalizedDescriptionKey: "keys.validate.badURL".loc])
        }
        let body: [String: Any] = [
            "contents": [["parts": [["text": "ping"]]]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        // Shared session with the app's timeout: on the default shared session the key
        // check would hang up to the system ceiling of 60+ seconds with no clear failure.
        let (data, response) = try await LLMSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "GeminiValidate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: body])
        }
    }

    /// A short request to the MODEL, like the other two providers — not the model list. The list
    /// answers for a key with no money on the account and for a model that doesn't exist, so it
    /// would put a green "ok" exactly where every real request fails.
    func validateAnthropicKey(_ entry: APIKeyEntry, model modelToUse: String) async throws {
        let request = try AnthropicClient.request(model: modelToUse, system: nil, userText: "ping",
                                                  apiKey: entry.value, maxTokens: 16)
        // Shared session with the app's timeout (see `validateOpenAIKey`).
        let (data, response) = try await LLMSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            // The domain ends in "Validate" so `classifyKeyFailure` maps the status code.
            throw NSError(domain: "AnthropicValidate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: body])
        }
    }
}
