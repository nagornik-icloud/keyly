import SwiftUI

/// The "Add API key" sheet WITH its saving — so any window can show it, not only the main one
/// (the guide asks for a key on its "Voice" step).
///
/// The look is `APIKeyAddSheetView`; this adds what used to live inside `OnboardingView`: the
/// sheet's own fields, which providers it offers, and the write to `APIKeyStore`. What the caller
/// does after the save (check the key, close the sheet) stays with the caller — `onSaved`.
struct APIKeyAddFlowSheet: View {
    /// The picker the sheet was opened from: the recognition picker offers only providers that can
    /// recognise speech, the processing picker assigns the new key to processing, a custom module
    /// gets the key when it has none; `nil` (the keys list) keeps the store's own rules.
    let context: APIKeyContext?
    let onCancel: () -> Void
    /// The key is already in the store — the new entry.
    let onSaved: (APIKeyEntry) -> Void

    @State private var provider: APIProvider
    @State private var name = ""
    @State private var value = ""
    /// A save is waiting for the Keychain read: a second press must not add the key twice.
    @State private var saving = false

    init(provider: APIProvider, context: APIKeyContext?,
         onCancel: @escaping () -> Void, onSaved: @escaping (APIKeyEntry) -> Void) {
        _provider = State(initialValue: provider)
        self.context = context
        self.onCancel = onCancel
        self.onSaved = onSaved
    }

    var body: some View {
        APIKeyAddSheetView(
            provider: $provider,
            name: $name,
            value: $value,
            providers: context == .voiceToText ? APIProvider.transcribing : APIProvider.allCases,
            onCancel: onCancel,
            onSave: {
                guard !saving else { return }
                saving = true
                // Saved before the Keychain read ends, the key would be judged against an empty,
                // not-yet-read list ("no feature has a key") and take features over from the keys
                // they really have. Only when macOS is still asking for the Keychain password.
                APIKeyStore.shared.afterKeysLoaded {
                    onSaved(save())
                    saving = false
                }
            }
        )
    }

    private func save() -> APIKeyEntry {
        let store = APIKeyStore.shared
        let entry = store.addKey(provider: provider, name: name, value: value,
                                 model: nil, addedForPolish: context == .textPolish)
        assignToCustomModuleIfKeyless(entry, store: store)
        return entry
    }

    /// A key added from a custom module's screen goes to THAT module when it has no working key.
    ///
    /// `addKey` fills only the built-in features. A module whose key had been deleted keeps an
    /// explicit empty choice, so a key added right from its screen ("add a key", the missing-key
    /// toast) stayed unassigned: the sheet closed, and the module still said "no key".
    private func assignToCustomModuleIfKeyless(_ entry: APIKeyEntry, store: APIKeyStore) {
        guard case .customModule = context, let context,
              store.entry(for: store.currentSelection(for: context)) == nil else { return }
        store.select(context: context,
                     selection: APIKeySelection(provider: entry.provider, keyId: entry.id,
                                                model: entry.model ?? entry.provider.defaultModel))
    }
}
