import Foundation

/// Persists API keys in Keychain (never in UserDefaults) and moves old plain-text copies
/// there once. Same envelope format and the same "never overwrite unreadable data" rule
/// as `VersionedStore`: keys are issued by the provider and cannot be recovered.
@MainActor
final class APIKeyVault {
    /// Where keys lived as plain text before; still read once for migration.
    static let plaintextKey = "apiKeys.storage"

    private let vault: any SecretBlobStore & Sendable
    private let defaults: UserDefaults

    /// Until the first read finishes the list is unknown, not empty (`KeyListState`).
    private(set) var state: KeyListState = .reading

    /// The keys could not be read yet or at all (still reading, Keychain denied, unreadable data,
    /// tool run). The list is then "unknown", not "none" — nothing may be reset because of it.
    var keysUnknown: Bool { state.keysUnknown }

    init(vault: any SecretBlobStore & Sendable = KeychainBlobStore(account: "apiKeys"),
         defaults: UserDefaults = .standard) {
        self.vault = vault
        self.defaults = defaults
    }

    /// Screenshot/probe runs: the list right away, never from Keychain — they must not move or erase
    /// the user's real keys. `nil` = a real run, the keys come from `load()`.
    func toolRunKeys() -> [APIKeyEntry]? {
        guard AppRunMode.isToolRun else { return nil }
        state = .unreadable
        #if DEBUG
        // Demo keys live only in memory: writes stay blocked, nothing reaches Keychain.
        if DemoContent.isActive { return DemoContent.apiKeys }
        #endif
        return []
    }

    func load() async -> [APIKeyEntry] {
        let plaintext = defaults.data(forKey: Self.plaintextKey) ?? legacyPlaintext()
        let vault = self.vault
        // Off the main thread: `SecItemCopyMatching` waits while macOS asks for the Keychain
        // password, and on the main thread that froze the launch until it was answered.
        let outcome = await Task.detached(priority: .userInitiated) {
            SecretMigration.moveIfNeeded(vault: vault, plaintext: plaintext)
        }.value
        if outcome.plaintextMayBeErased {
            erasePlaintext()
        }
        let decoded: (keys: [APIKeyEntry], fine: Bool)
        switch outcome {
        case .moved(let data):
            Log.info(.app, "API keys moved from settings to Keychain")
            decoded = decode(data)
        case .alreadyInVault(let data):
            decoded = decode(data)
        case .nothingToMove:
            decoded = ([], true)
        case .failed:
            // Keychain denied or broken. Keys may exist there, so writing now could replace
            // them: block writes for this launch and work from the plain copy, if any.
            Log.error(.app, "API keys: Keychain unavailable, writes blocked until restart")
            decoded = decode(plaintext)
        }
        state = KeyListState.afterRead(outcome, decodedFine: decoded.fine)
        return decoded.keys
    }

    @discardableResult
    func save(_ keys: [APIKeyEntry]) -> Bool {
        guard state.allowsWrites else {
            Log.error(.app, state == .reading
                      ? "API keys: write refused — stored keys are still being read"
                      : "API keys: write refused — stored keys could not be read at launch")
            return false
        }
        do {
            try vault.write(try StoreEnvelope.encode(keys))
            return true
        } catch {
            Log.error(.app, "API keys: Keychain write failed")
            return false
        }
    }

    /// `fine == false` — the data is there but unreadable (`KeyListState.afterRead` then blocks writes).
    private func decode(_ data: Data?) -> (keys: [APIKeyEntry], fine: Bool) {
        switch StoreEnvelope.decode(data, as: APIKeyEntry.self) {
        case .empty:
            return ([], true)
        case .ok(let items, _):
            return (items, true)
        case .corrupted(_, let reason):
            Log.error(.app, "API keys: stored data unreadable (\(LogSanitizer.sanitize(reason))), writes blocked")
            return ([], false)
        }
    }

    /// Before the rename keys lived in the old app's domain; the settings migration skips
    /// them on purpose, so they are read straight from there.
    private func legacyPlaintext() -> Data? {
        guard AppIdentity.isReleaseIdentity else { return nil }
        return defaults.persistentDomain(forName: AppIdentity.legacyBundleID)?[Self.plaintextKey] as? Data
    }

    private func erasePlaintext() {
        defaults.removeObject(forKey: Self.plaintextKey)
        guard AppIdentity.isReleaseIdentity,
              var legacy = defaults.persistentDomain(forName: AppIdentity.legacyBundleID),
              legacy[Self.plaintextKey] != nil else { return }
        legacy.removeValue(forKey: Self.plaintextKey)
        defaults.setPersistentDomain(legacy, forName: AppIdentity.legacyBundleID)
    }
}
