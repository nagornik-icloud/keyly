import Foundation
import Testing
@testable import KeylyLogic

/// Tests leave nothing in ~/Library/Preferences: settings-dependent tests
/// run on `InMemoryDefaults`, and a new per-test suite would bring the litter back silently.
@Suite("Тесты не мусорят в ~/Library/Preferences")
struct InMemoryDefaultsTests {

    /// Every call the tested code makes stays in memory: the fixed backing suite gets nothing.
    @Test("Чтение и запись — в памяти, на диск ничего не уходит")
    func roundTripStaysInMemory() {
        let defaults = InMemoryDefaults()
        defaults.set("x", forKey: "s")
        defaults.set(["a", "b"], forKey: "list")
        defaults.set([["k": 1]], forKey: "items")
        #expect(defaults.string(forKey: "s") == "x")
        #expect(defaults.stringArray(forKey: "list") == ["a", "b"])
        #expect(defaults.array(forKey: "items")?.count == 1)
        #expect(defaults.dictionaryRepresentation().keys.sorted() == ["items", "list", "s"])
        defaults.removeObject(forKey: "s")
        #expect(defaults.object(forKey: "s") == nil)
        #expect(InMemoryDefaults().object(forKey: "list") == nil, "каждый экземпляр — свой чистый набор")

        let backing = UserDefaults.standard.persistentDomain(forName: "keyly.tests.inmemory") ?? [:]
        #expect(backing.isEmpty, "запись обошла память и ушла в настройки на диске")
    }

    /// The class, not the case: a test that opens its own suite writes a plist per run again.
    @Test("Ни один тест не открывает свой набор настроек на диске")
    func noSuitesInTests() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let suite = try NSRegularExpression(pattern: #"UserDefaults\(\s*suiteName:"#)
        var offenders: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path)
        where name.hasSuffix(".swift") && name != "InMemoryDefaults.swift" && name != "InMemoryDefaultsTests.swift" {
            let text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            if suite.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
                offenders.append(name)
            }
        }
        #expect(offenders.isEmpty, "настройки в тестах — через InMemoryDefaults: \(offenders)")
    }
}
