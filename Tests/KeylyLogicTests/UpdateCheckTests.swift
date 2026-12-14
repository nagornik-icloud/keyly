import Testing
import Foundation
@testable import KeylyLogic

/// "Check for updates": the version read from where the latest-release page redirected, and
/// the answer the button shows. The request itself is not run here.
struct UpdateCheckTests {

    private let tagPage = URL(string: "https://github.com/nagornik-icloud/keyly/releases/tag/v3.0.2")!

    @Test func версияИзАдресаВерсии() {
        #expect(UpdateCheck.version(fromReleaseURL: tagPage) == "3.0.2")
        #expect(UpdateCheck.version(fromReleaseURL:
            URL(string: "https://github.com/nagornik-icloud/keyly/releases/tag/3.2")!) == "3.2")
        #expect(UpdateCheck.version(fromReleaseURL:
            URL(string: "https://github.com/Nagornik-iCloud/Keyly/releases/tag/V3.10.0/")!) == "3.10.0")
    }

    /// Any page but a tag page of this repository — no version: no release yet, another
    /// repository, another host, a tag that is not a version.
    @Test func чужойАдресБезВерсии() {
        for address in [
            "https://github.com/nagornik-icloud/keyly/releases",
            "https://github.com/nagornik-icloud/keyly/releases/latest",
            "https://github.com/someone/keyly/releases/tag/v9.0.0",
            "https://example.com/nagornik-icloud/keyly/releases/tag/v9.0.0",
            "https://github.com/nagornik-icloud/keyly/releases/tag/v3.1.0/assets",
            "https://github.com/nagornik-icloud/keyly/releases/tag/beta",
            "https://github.com/nagornik-icloud/keyly/releases/tag/v3.1.0-beta",
            "https://github.com/nagornik-icloud/keyly/releases/tag/v3..1",
        ] {
            #expect(UpdateCheck.version(fromReleaseURL: URL(string: address)!) == nil, "\(address)")
        }
    }

    /// Part by part as numbers, not as text.
    @Test func сравнениеВерсий() {
        #expect(UpdateCheck.isNewer("3.10", than: "3.9"))
        #expect(!UpdateCheck.isNewer("3.9", than: "3.10"))
        #expect(!UpdateCheck.isNewer("3.0.2", than: "3.1.0"))
        #expect(UpdateCheck.isNewer("3.1.1", than: "3.1.0"))
        #expect(UpdateCheck.isNewer("4", than: "3.99.99"))
        #expect(!UpdateCheck.isNewer("3.1", than: "3.1.0"))
        #expect(!UpdateCheck.isNewer("3.1.0", than: "3.1"))
        #expect(UpdateCheck.isNewer("3.1.0.1", than: "3.1"))
    }

    /// Installed 3.1.0 against the release v3.0.2 — up to date: nothing newer to get.
    @Test func установленаНовееВыпуска() {
        #expect(UpdateCheck.outcome(currentVersion: "3.1.0", finalURL: tagPage) == .upToDate)
        #expect(UpdateCheck.outcome(currentVersion: "3.0.2", finalURL: tagPage) == .upToDate)
    }

    /// A later release — its version and its page, which "Download" opens.
    @Test func естьНоваяВерсия() {
        #expect(UpdateCheck.outcome(currentVersion: "3.0.1", finalURL: tagPage)
                == .newer(version: "3.0.2", page: tagPage))
        let tenth = URL(string: "https://github.com/nagornik-icloud/keyly/releases/tag/v3.10.0")!
        #expect(UpdateCheck.outcome(currentVersion: "3.9.5", finalURL: tenth)
                == .newer(version: "3.10.0", page: tenth))
    }

    /// No answer, a page with no version, or an unreadable installed version — "Couldn't check".
    @Test func неУдалосьПроверить() {
        #expect(UpdateCheck.outcome(currentVersion: "3.1.0", finalURL: nil) == .failed)
        #expect(UpdateCheck.outcome(currentVersion: "3.1.0",
                                    finalURL: URL(string: "https://github.com/nagornik-icloud/keyly/releases")!) == .failed)
        #expect(UpdateCheck.outcome(currentVersion: "", finalURL: tagPage) == .failed)
    }
}
