import Foundation
import Testing

/// The version number, the "What's new" card and the changelog are released together.
///
/// Version 3.1.1 went out with a card that named 3.1.1 and told about 3.1.0: the title takes the
/// version from the build, the text is an ordinary string, and nothing tied one to the other. Now
/// the text carries its version in the catalog's `comment`, and raising the version without
/// rewriting the card fails here.
struct ReleaseNotesTests {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Every configuration's MARKETING_VERSION; Debug and Release must not drift apart.
    private func versions() throws -> Set<String> {
        let project = try text("Keyly.xcodeproj/project.pbxproj")
        return Set(project.matches(of: /MARKETING_VERSION = ([0-9.]+);/).map { String($0.1) })
    }

    @Test("Карточка «Что нового» написана для выпускаемой версии")
    func cardBelongsToThisVersion() throws {
        let versions = try versions()
        #expect(versions.count == 1)
        let data = try Data(contentsOf: Self.root.appendingPathComponent("Keyly/Resources/Localizable.xcstrings"))
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        let card = try #require(strings["whatsNew.body"] as? [String: Any])
        #expect(card["comment"] as? String == versions.first,
                "Rewrite whatsNew.body for this version, then put the version into its comment")
    }

    @Test("Список изменений начинается с выпускаемой версии")
    func changelogStartsWithThisVersion() throws {
        let first = try text("CHANGELOG.md").firstMatch(of: /(?m)^## ([0-9.]+)/)
        #expect(first.map { String($0.1) } == (try versions().first))
    }
}
