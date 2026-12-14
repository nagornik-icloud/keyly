import Foundation
import Testing
@testable import KeylyLogic

/// Import → "Revert": the module-to-key bindings come back.
///
/// Import clears them (an export can't carry keys), and "Revert" used to restore only what the
/// file carries — typos, voice and custom modules stayed "not selected". The stores themselves
/// (`APIKeyStore`, `UserDefaults`, Keychain) are not linkable here; what is checked is the backup
/// file carrying the bindings through the round trip and the decision applied to them.
@Suite("Settings backup: key bindings")
struct KeyBindingsSnapshotTests {

    private let typosKey = UUID()
    private let voiceKey = UUID()
    private let moduleId = UUID()

    private var snapshot: KeyBindingsSnapshot {
        KeyBindingsSnapshot(
            errorFix: APIKeySelection(provider: .anthropic, keyId: typosKey, model: "claude-haiku-5-5"),
            voiceToText: APIKeySelection(provider: .gemini, keyId: voiceKey, model: "gemini-flash-latest"),
            textPolish: .own(APIKeySelection(provider: .anthropic, keyId: typosKey, model: "claude-sonnet-5-5")),
            customModules: [moduleId: APIKeySelection(provider: .gemini, keyId: voiceKey, model: "gemini-3.8-flash")])
    }

    private func bundle(bindings: KeyBindingsSnapshot?) -> SettingsBundle {
        SettingsBundle(schemaVersion: SettingsBundle.currentSchema, appVersion: "3.0",
                       exportedAt: Date(timeIntervalSince1970: 0), snippets: [], customModules: [],
                       appLaunchShortcuts: [], defaults: [:], keyBindings: bindings)
    }

    private func roundTrip(_ value: SettingsBundle) throws -> SettingsBundle {
        try JSONDecoder().decode(SettingsBundle.self, from: JSONEncoder().encode(value))
    }

    @Test("Автобэкап с привязками переживает запись и чтение — откат вернёт их как были")
    func backupCarriesBindings() throws {
        let restored = try roundTrip(bundle(bindings: snapshot))
        #expect(restored.keyBindings == snapshot)
    }

    @Test("Экспорт без привязок не пишет поле вовсе, и старый файл без поля читается")
    func exportHasNoBindings() throws {
        let data = try JSONEncoder().encode(bundle(bindings: nil))
        let json = String(data: data, encoding: .utf8) ?? ""
        #expect(!json.contains("keyBindings"))
        #expect(try roundTrip(bundle(bindings: nil)).keyBindings == nil)
    }

    @Test("В привязках нет значений ключей — только номера, провайдеры и модели")
    func bindingsCarryNoSecrets() throws {
        let json = String(data: try JSONEncoder().encode(bundle(bindings: snapshot)), encoding: .utf8) ?? ""
        for forbidden in ["apiKey", "api_key", "sk-", "AIza", "value"] {
            #expect(!json.contains(forbidden), "в бэкапе встретилось «\(forbidden)»")
        }
    }

    @Test("Импорт файла экспорта обнуляет привязки, откат к бэкапу возвращает их")
    func importClearsRevertRestores() {
        #expect(KeyBindingsSnapshot.onApply(fileBindings: nil, isRevert: false) == .clear)
        #expect(KeyBindingsSnapshot.onApply(fileBindings: snapshot, isRevert: true) == .restore(snapshot))
    }

    @Test("Откат к бэкапу прежней версии (без привязок) ничего не стирает сверх импорта")
    func oldBackupKeeps() {
        #expect(KeyBindingsSnapshot.onApply(fileBindings: nil, isRevert: true) == .keep)
    }

    @Test("Импорт файла, где привязки есть (бэкап этого Мака), возвращает их, а не обнуляет")
    func importingABackupRestores() {
        #expect(KeyBindingsSnapshot.onApply(fileBindings: snapshot, isRevert: false) == .restore(snapshot))
    }
}
