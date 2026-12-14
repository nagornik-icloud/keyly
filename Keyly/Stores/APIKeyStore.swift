import Foundation
import SwiftUI
import Combine

@MainActor
final class APIKeyStore: ObservableObject {

    static let shared = APIKeyStore()

    @Published private(set) var keys: [APIKeyEntry] = []
    /// The Keychain read hasn't finished. It runs off the main thread so a Keychain password prompt
    /// doesn't hold the launch; until then `keys` is empty because it is NOT KNOWN (`keysUnknown`).
    @Published private(set) var keysLoading = false
    @Published var selectedErrorFix: APIKeySelection
    @Published var selectedVoiceToText: APIKeySelection
    /// Voice processing's own choice; `nil` = "same as recognition" (see `TextPolishSelection`).
    @Published private(set) var selectedTextPolish: TextPolishSelection?
    @Published private var customSelections: [UUID: APIKeySelection]

    /// Sentinel for "no key selected". BYOK only: there is no shared built-in key anymore;
    /// until the user adds their own, AI modules show "no key".
    static let noKeyId = APIKeySelectionRules.noKeyId

    private let defaults = UserDefaults.standard
    private let keyVault = APIKeyVault()
    private let selectedErrorFixStorage = "apiKeys.selected.errorFix"
    private let selectedVoiceStorage = "apiKeys.selected.voiceToText"
    private let selectedTextPolishStorage = "apiKeys.selected.textPolish"
    private let customSelectionsStorage = "apiKeys.selected.customModules"

    /// Waiting for the Keychain read (`afterKeysLoaded`).
    private var afterLoad: [() -> Void] = []

    private static func emptySelection() -> APIKeySelection {
        APIKeySelectionRules.emptySelection()
    }

    private init() {
        let defaultSelection = APIKeyStore.emptySelection()
        let loadedErrorSel = APIKeyStore.loadSelection(defaults: defaults, key: selectedErrorFixStorage) ?? defaultSelection
        let loadedVoiceSel = APIKeyStore.loadSelection(defaults: defaults, key: selectedVoiceStorage) ?? defaultSelection
        let loadedCustomSelections = APIKeyStore.loadCustomSelections(defaults: defaults, key: customSelectionsStorage)

        self.selectedErrorFix = loadedErrorSel
        self.selectedVoiceToText = loadedVoiceSel
        self.selectedTextPolish = APIKeyStore.loadTextPolishSelection(defaults: defaults, key: selectedTextPolishStorage)
        self.customSelections = loadedCustomSelections

        // The bindings above are plain settings and are read at once; the keys come from Keychain.
        // Tool runs never touch Keychain and get their list synchronously (snapshots render at once).
        if let toolKeys = keyVault.toolRunKeys() {
            keys = toolKeys
        } else {
            keysLoading = true
            Task { await loadKeys() }
        }
    }

    private func loadKeys() async {
        let loaded = await keyVault.load()
        keys = loaded
        keysLoading = false
        // Only now: with the list unknown, "the key is gone" can't be told from "not read yet".
        ensureSelectionsValid()
        NotificationCenter.default.post(name: .apiKeysLoaded, object: self)
        let waiting = afterLoad
        afterLoad = []
        waiting.forEach { $0() }
    }

    /// Runs `action` once the Keychain read has finished — at once if it already has.
    ///
    /// Adding a key earlier would judge "this feature has no key" against the empty, not-yet-read
    /// list and take the feature over from the key it really has; the write would also replace
    /// keys still unread.
    func afterKeysLoaded(_ action: @escaping () -> Void) {
        if keysLoading { afterLoad.append(action) } else { action() }
    }

    /// For a shortcut pressed while the Keychain is still being read: waits for the read, at most
    /// `limit`. `false` — still reading (macOS is asking for the Keychain password): the feature says
    /// so instead of "no key", and the press does not fire minutes later, when the password is typed.
    /// Two seconds: a normal read takes milliseconds, a password prompt as long as the person takes.
    func keysReady(within limit: Duration = .seconds(2)) async -> Bool {
        guard keysLoading else { return true }
        return await withCheckedContinuation { continuation in
            var answered = false
            let answer: (Bool) -> Void = { loaded in
                guard !answered else { return }
                answered = true
                continuation.resume(returning: loaded)
            }
            afterKeysLoaded { answer(true) }
            Task {
                try? await Task.sleep(for: limit)
                answer(false)
            }
        }
    }

    var hasAnyKey: Bool { !keys.isEmpty }

    /// The key list is not known: still being read, or it could not be read (demo/QA run, Keychain
    /// refused, unreadable data). `keys` is then "unknown", not "none". Anything that reacts to keys
    /// disappearing must stand still — same rule as `ensureSelectionsValid`. Redraws follow
    /// `keysLoading`, which flips when the read ends.
    var keysUnknown: Bool { keyVault.keysUnknown }

    /// Keys exist, but none of them can recognise speech (only Claude keys). Screens say "an
    /// OpenAI or Gemini key is needed" instead of "add a key" — the user HAS added one.
    var hasTranscribingKey: Bool {
        keys.contains { $0.provider.canTranscribe }
    }

    var hasOnlyNonTranscribingKeys: Bool {
        !keys.isEmpty && !keys.contains { $0.provider.canTranscribe }
    }

    func availableKeys(for provider: APIProvider) -> [APIKeyEntry] {
        keys.filter { $0.provider == provider }
    }

    /// `addedForPolish` — the key was added from the voice processing picker: it goes there.
    func addKey(provider: APIProvider, name: String, value: String, model: String?,
                addedForPolish: Bool = false) -> APIKeyEntry {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = model?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalModel = (cleanModel?.isEmpty == false) ? cleanModel : nil
        let entry = APIKeyEntry(
            id: UUID(),
            name: cleanName.isEmpty ? "\(provider.title) Key" : cleanName,
            value: cleanValue,
            provider: provider,
            isBuiltin: false,
            model: finalModel
        )
        // Read BEFORE the key is added: "has a key" must describe the state the user saw.
        let targets = APIKeySelectionRules.targetsForNewKey(
            provider: provider,
            errorFixHasKey: self.entry(for: selectedErrorFix) != nil,
            recognitionHasKey: self.entry(for: currentSelection(for: .voiceToText)) != nil,
            polishHasOwnKey: polishHasLiveOwnKey,
            addedForPolish: addedForPolish)
        keys = keys + [entry]
        saveKeys()
        // BYOK UX: if the context has no valid key yet, select the new one right away
        // so AI modules work without an extra "choose a key" step.
        let newSelection = APIKeySelection(provider: provider, keyId: entry.id, model: entry.model ?? provider.defaultModel)
        if targets.contains(.errorFix) {
            selectedErrorFix = newSelection
            saveSelection(newSelection, key: selectedErrorFixStorage)
        }
        if targets.contains(.recognition) {
            selectedVoiceToText = newSelection
            saveSelection(newSelection, key: selectedVoiceStorage)
        }
        if targets.contains(.polish) {
            setTextPolish(.own(newSelection))
        }
        return entry
    }

    func updateKey(id: UUID, name: String, value: String, model: String? = nil) {
        guard let idx = keys.firstIndex(where: { $0.id == id }) else { return }
        var updated = keys
        updated[idx].name = name
        updated[idx].value = value
        if let model = model {
            let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
            updated[idx].model = trimmed.isEmpty ? nil : trimmed
        }
        keys = updated
        saveKeys()
    }

    func deleteKey(id: UUID) {
        if let idx = keys.firstIndex(where: { $0.id == id }) {
            var updated = keys
            updated.remove(at: idx)
            keys = updated
            saveKeys()
        }
        // Reset the selection if it pointed to the deleted key.
        if selectedErrorFix.keyId == id {
            selectedErrorFix = APIKeyStore.emptySelection()
            saveSelection(selectedErrorFix, key: selectedErrorFixStorage)
        }
        if selectedVoiceToText.keyId == id {
            selectedVoiceToText = APIKeyStore.emptySelection()
            saveSelection(selectedVoiceToText, key: selectedVoiceStorage)
        }
        // Processing's own key is gone → back to "same as recognition". The confirmation dialog
        // has already said where the text goes now (`polishAfterDeleting`).
        if let polish = selectedTextPolish, !polish.inheritsKey, polish.keyId == id {
            setTextPolish(nil)
        }
        if customSelections.values.contains(where: { $0.keyId == id }) {
            customSelections = customSelections.mapValues { sel in
                if sel.keyId == id {
                    return APIKeyStore.emptySelection()
                }
                return sel
            }
            saveCustomSelections()
        }
    }

    func select(context: APIKeyContext, selection: APIKeySelection) {
        let normalized = normalize(selection: selection)
        switch context {
        case .errorFix:
            selectedErrorFix = normalized
            saveSelection(normalized, key: selectedErrorFixStorage)
        case .voiceToText:
            // The recognition barrier holds on WRITE too: a key that can't recognise speech must
            // not be stored as the voice key, wherever the request came from.
            guard normalized.provider.canTranscribe else {
                Log.warn(.app, "Ключ \(normalized.provider.title) не умеет распознавать речь — в распознавание не назначен")
                return
            }
            selectedVoiceToText = normalized
            saveSelection(normalized, key: selectedVoiceStorage)
        case .textPolish:
            setTextPolish(.own(normalized))
        case .customModule(let id):
            customSelections[id] = normalized
            saveCustomSelections()
        }
    }

    /// "Same as recognition" for processing: drops its own choice (key AND model).
    func resetTextPolishToRecognition() {
        setTextPolish(nil)
    }

    /// Whether processing follows the recognition key right now (including the case where its
    /// own key was deleted).
    var textPolishInheritsKey: Bool { polishResolution.inheritsKey }

    func currentSelection(for context: APIKeyContext) -> APIKeySelection {
        switch context {
        case .errorFix: return normalize(selection: selectedErrorFix)
        case .voiceToText:
            return normalize(selection: APIKeySelectionRules.recognitionSelection(selectedVoiceToText))
        case .textPolish:
            return normalize(selection: polishResolution.selection)
        case .customModule(let id):
            // A new module gets the DEFAULT key — the first one added. It used to start with an
            // empty selection, and even with the product already set up the user had to assign
            // a key to every new module by hand.
            let sel = customSelections[id] ?? defaultSelection()
            return normalize(selection: sel)
        }
    }

    /// The default key is the FIRST one added. Not "any": the order of adding reflects intent,
    /// and the user expects a new module to take the key they set up first, not a random one
    /// from the list.
    func defaultSelection() -> APIKeySelection {
        guard let first = keys.first else { return APIKeyStore.emptySelection() }
        return APIKeySelection(provider: first.provider,
                               keyId: first.id,
                               model: first.model ?? first.provider.defaultModel)
    }

    func model(for context: APIKeyContext) -> String {
        let selection = currentSelection(for: context)
        if let model = selection.model, !model.isEmpty {
            return RetiredModels.usable(model, provider: selection.provider)
        }
        if let entry = entry(for: selection) {
            return RetiredModels.usable(entry.model ?? entry.provider.defaultModel, provider: entry.provider)
        }
        return selection.provider.defaultModel
    }

    func updateModel(for context: APIKeyContext, model: String) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        switch context {
        case .errorFix:
            var sel = selectedErrorFix
            sel.model = trimmed
            selectedErrorFix = sel
            saveSelection(sel, key: selectedErrorFixStorage)
        case .voiceToText:
            var sel = selectedVoiceToText
            sel.model = trimmed
            selectedVoiceToText = sel
            saveSelection(sel, key: selectedVoiceStorage)
        case .textPolish:
            // While "same as recognition", only the model becomes processing's own — the key keeps
            // following recognition.
            setTextPolish(APIKeySelectionRules.polishSelectionAfterModelChange(
                stored: polishHasLiveOwnKey ? selectedTextPolish : inheritedPolishOrNil,
                recognitionProvider: currentSelection(for: .voiceToText).provider,
                model: trimmed))
        case .customModule(let id):
            // While the keys are being read the default key isn't known: pinning a choice now would
            // tie the module to "no key".
            guard customSelections[id] != nil || !keysLoading else { return }
            // No own choice yet = the module shows the DEFAULT key (see `currentSelection`); changing the
            // model must keep that key, not start from an empty selection and drop it.
            var sel = customSelections[id] ?? defaultSelection()
            sel.model = trimmed
            customSelections[id] = sel
            saveCustomSelections()
        }
    }

    func entry(for selection: APIKeySelection) -> APIKeyEntry? {
        keys.first(where: { $0.id == selection.keyId && $0.provider == selection.provider })
    }

    /// What deleting `keyId` does to voice processing — for the confirmation text.
    func polishAfterDeleting(keyId: UUID) -> APIKeySelectionRules.PolishAfterDelete {
        APIKeySelectionRules.polishAfterDeleting(
            keyId: keyId,
            stored: polishHasLiveOwnKey ? selectedTextPolish : nil,
            recognitionKeyId: entry(for: currentSelection(for: .voiceToText))?.id ?? Self.noKeyId)
    }

    /// Whether the key stands everywhere its provider can work (the "Active" label).
    func isActiveEverywhere(_ key: APIKeyEntry) -> Bool {
        APIKeySelectionRules.isActiveEverywhere(
            keyId: key.id, provider: key.provider,
            errorFixKeyId: entry(for: currentSelection(for: .errorFix))?.id ?? Self.noKeyId,
            recognitionKeyId: entry(for: currentSelection(for: .voiceToText))?.id ?? Self.noKeyId,
            polishKeyId: entry(for: currentSelection(for: .textPolish))?.id ?? Self.noKeyId)
    }


    // MARK: - Processing selection

    private var polishResolution: APIKeySelectionRules.PolishResolution {
        APIKeySelectionRules.polishSelection(
            stored: selectedTextPolish,
            recognition: APIKeySelectionRules.recognitionSelection(selectedVoiceToText),
            isLive: { [keys, keysLoading] sel in
                keysLoading || keys.contains { $0.id == sel.keyId && $0.provider == sel.provider }
            })
    }

    /// While the keys are being read, processing's own key counts as present: "not read yet" must
    /// not turn it into "same as recognition" — a model picked meanwhile would write that over
    /// processing's own key.
    private var polishHasLiveOwnKey: Bool {
        guard let polish = selectedTextPolish, !polish.inheritsKey else { return false }
        return keysLoading
            || entry(for: APIKeySelection(provider: polish.provider, keyId: polish.keyId, model: nil)) != nil
    }

    /// The stored "same as recognition + own model", if that is what is stored.
    private var inheritedPolishOrNil: TextPolishSelection? {
        guard let polish = selectedTextPolish, polish.inheritsKey else { return nil }
        return polish
    }

    private func setTextPolish(_ value: TextPolishSelection?) {
        selectedTextPolish = value
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: selectedTextPolishStorage)
        } else {
            defaults.removeObject(forKey: selectedTextPolishStorage)
        }
    }

    private func ensureSelectionsValid() {
        // Keys unreadable ≠ keys deleted: resetting here would wipe every module's key
        // choice in the user's real settings (it did, during screenshot runs).
        guard !keyVault.keysUnknown else { return }
        if entry(for: selectedErrorFix) == nil {
            selectedErrorFix = APIKeyStore.emptySelection()
            saveSelection(selectedErrorFix, key: selectedErrorFixStorage)
        }
        if entry(for: selectedVoiceToText) == nil || !selectedVoiceToText.provider.canTranscribe {
            selectedVoiceToText = APIKeyStore.emptySelection()
            saveSelection(selectedVoiceToText, key: selectedVoiceStorage)
        }
        // Own processing key deleted while the app was not running → "same as recognition".
        if let polish = selectedTextPolish, !polish.inheritsKey, !polishHasLiveOwnKey {
            setTextPolish(nil)
        }
        for (id, sel) in customSelections {
            if entry(for: sel) == nil {
                customSelections[id] = APIKeyStore.emptySelection()
            }
        }
        saveCustomSelections()
    }

    private func normalize(selection: APIKeySelection) -> APIKeySelection {
        var sel = selection
        if sel.model == nil || sel.model?.isEmpty == true {
            if let entry = entry(for: sel) {
                sel.model = entry.model ?? entry.provider.defaultModel
            } else {
                sel.model = sel.provider.defaultModel
            }
        }
        return sel
    }

    /// Where the key is used — the line under the key and the delete warning: the list of what
    /// will break must be specific, otherwise the cost of deleting can't be judged.
    ///
    /// `customModuleIds` — the modules that exist, in the window's order: a binding left behind by a
    /// deleted module used to show up as one more "New module" under the key. Each module is read
    /// the way it works (`currentSelection`), so one on the default key counts too.
    func uses(of keyId: UUID, customModuleIds: [UUID]) -> [APIKeyUsage.Use] {
        APIKeyUsage.uses(of: keyId, in: APIKeyUsage.Bindings(
            errorFix: currentSelection(for: .errorFix).keyId,
            recognition: currentSelection(for: .voiceToText).keyId,
            processingOwn: polishOwnKeyId,
            customModules: customModuleIds.map { ($0, currentSelection(for: .customModule($0)).keyId) }))
    }

    /// The key processing uses as its OWN choice (not inherited), or nil.
    private var polishOwnKeyId: UUID? {
        polishHasLiveOwnKey ? selectedTextPolish?.keyId : nil
    }

    /// Clears ALL module-to-key bindings.
    ///
    /// Needed by import: the export file has no keys and can't have them, and a saved binding
    /// would point to a key from ANOTHER machine — the module would look configured and silently
    /// not work. The keys already set up on this computer are left untouched.
    func clearAllSelections() {
        selectedErrorFix = APIKeyStore.emptySelection()
        saveSelection(selectedErrorFix, key: selectedErrorFixStorage)
        selectedVoiceToText = APIKeyStore.emptySelection()
        saveSelection(selectedVoiceToText, key: selectedVoiceStorage)
        setTextPolish(nil)
        customSelections = [:]
        saveCustomSelections()
        Log.info(.app, "Привязки модулей к ключам обнулены (импорт настроек)")
    }

    /// The bindings as stored — for the automatic pre-import backup.
    func bindingsSnapshot() -> KeyBindingsSnapshot {
        KeyBindingsSnapshot(errorFix: selectedErrorFix, voiceToText: selectedVoiceToText,
                            textPolish: selectedTextPolish, customModules: customSelections)
    }

    /// Puts back bindings from the automatic backup ("Revert" after an import). A binding to a key
    /// deleted since then becomes "not selected" by the same rule as at launch.
    func restoreBindings(_ snapshot: KeyBindingsSnapshot) {
        selectedErrorFix = snapshot.errorFix
        saveSelection(selectedErrorFix, key: selectedErrorFixStorage)
        selectedVoiceToText = snapshot.voiceToText
        saveSelection(selectedVoiceToText, key: selectedVoiceStorage)
        setTextPolish(snapshot.textPolish)
        customSelections = snapshot.customModules
        saveCustomSelections()
        ensureSelectionsValid()
        Log.info(.app, "Привязки модулей к ключам восстановлены из бэкапа (откат импорта)")
    }

    private func saveKeys() {
        guard !keyVault.save(keys) else { return }
        // Without this the key lives only in memory and silently vanishes on restart.
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "apiKeys.saveFailed.title".loc
        alert.informativeText = "apiKeys.saveFailed.message".loc
        alert.runModal()
    }

    private static func loadSelection(defaults: UserDefaults, key: String) -> APIKeySelection? {
        guard let data = defaults.data(forKey: key),
              let selection = try? JSONDecoder().decode(APIKeySelection.self, from: data) else { return nil }
        return selection
    }

    private static func loadTextPolishSelection(defaults: UserDefaults, key: String) -> TextPolishSelection? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TextPolishSelection.self, from: data)
    }

    private static func loadCustomSelections(defaults: UserDefaults, key: String) -> [UUID: APIKeySelection] {
        guard let data = defaults.data(forKey: key),
              let selection = try? JSONDecoder().decode([UUID: APIKeySelection].self, from: data) else { return [:] }
        return selection
    }

    private func saveSelection(_ selection: APIKeySelection, key: String) {
        if let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: key)
        }
    }

    private func saveCustomSelections() {
        if let data = try? JSONEncoder().encode(customSelections) {
            defaults.set(data, forKey: customSelectionsStorage)
        }
    }
}

extension Notification.Name {
    /// The Keychain read finished: `APIKeyStore.keys` and `keysUnknown` are now what is stored.
    static let apiKeysLoaded = Notification.Name("apiKeysLoaded")
}
