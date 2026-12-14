import Foundation

/// Settings that live only in memory — for tests of code that takes a `UserDefaults`.
///
/// A suite per test (`UserDefaults(suiteName: "…\(UUID())")`) left a plist in the user's
/// ~/Library/Preferences on every run: `removePersistentDomain` empties the file but does not
/// delete it, and 172 of them had piled up (four more with each pre-commit run).
/// Here every read and write the tested code uses is answered from a dictionary, so nothing
/// reaches the preferences daemon.
///
/// The backing suite name is fixed: should some `UserDefaults` method ever bypass these
/// overrides, the damage is one known file (`keyly.tests.inmemory.plist`), not a new one per run.
final class InMemoryDefaults: UserDefaults, @unchecked Sendable {

    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "keyly.tests.inmemory")!
    }

    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
    override func removeObject(forKey defaultName: String) { values[defaultName] = nil }
    override func dictionaryRepresentation() -> [String: Any] { values }

    // The typed readers the tested code calls, answered from the same dictionary — not left to
    // the base class, whose routing through `object(forKey:)` is not a documented contract.
    override func string(forKey defaultName: String) -> String? { values[defaultName] as? String }
    override func array(forKey defaultName: String) -> [Any]? { values[defaultName] as? [Any] }
    override func stringArray(forKey defaultName: String) -> [String]? { values[defaultName] as? [String] }
    override func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    override func bool(forKey defaultName: String) -> Bool { values[defaultName] as? Bool ?? false }
}
