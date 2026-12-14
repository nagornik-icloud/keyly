import Foundation

/// "Check for updates" in Settings → About: what ONE request, made on a click, answers.
///
/// The repository's latest-release page redirects to that release's page, `…/releases/tag/vX.Y.Z`,
/// so the version is read from the URL the request ended on: no API (api.github.com limits calls
/// without sign-in) and no page parsing. Nothing is checked in the background — the check is a
/// button, and a request on every launch would be one nobody asked for.
enum UpdateCheck {

    static let latestReleaseURL = URL(string: "https://github.com/nagornik-icloud/keyly/releases/latest")!
    /// Where "Couldn't check" sends the person: the list of all releases.
    static let releasesURL = URL(string: "https://github.com/nagornik-icloud/keyly/releases")!

    enum Outcome: Equatable, Sendable {
        case upToDate
        /// A later release: its version without the "v", and its page — "Download" opens it.
        case newer(version: String, page: URL)
        case failed
    }

    /// The answer for the URL the latest-release request ended on; `nil` — the request failed.
    ///
    /// An installed version LATER than the release (a build of the next version) is "up to date":
    /// there is nothing newer to download.
    static func outcome(currentVersion: String, finalURL: URL?) -> Outcome {
        guard let finalURL, let latest = version(fromReleaseURL: finalURL),
              numericParts(currentVersion) != nil else { return .failed }
        return isNewer(latest, than: currentVersion) ? .newer(version: latest, page: finalURL) : .upToDate
    }

    /// "3.0.2" from `https://github.com/nagornik-icloud/keyly/releases/tag/v3.0.2`; `nil` for any
    /// other page — with no release yet GitHub does not land on a tag page at all.
    static func version(fromReleaseURL url: URL) -> String? {
        guard url.host?.lowercased() == "github.com" else { return nil }
        // "/", owner, repository, "releases", "tag" — the latest-release path with "tag" for "latest".
        let tagPage = Array(latestReleaseURL.pathComponents.dropLast()) + ["tag"]
        let path = url.pathComponents
        guard path.count == tagPage.count + 1,
              zip(path, tagPage).allSatisfy({ $0.lowercased() == $1.lowercased() }),
              let last = path.last else { return nil }
        let version = last.first == "v" || last.first == "V" ? String(last.dropFirst()) : last
        return numericParts(version) == nil ? nil : version
    }

    /// Whether `candidate` is a later version than `current`, compared part by part as numbers:
    /// 3.10 is later than 3.9 (as text it would sort before), and 3.1 is the same as 3.1.0.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        guard let new = numericParts(candidate), let old = numericParts(current) else { return false }
        for index in 0..<max(new.count, old.count) {
            let a = index < new.count ? new[index] : 0
            let b = index < old.count ? old[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// `[3, 10, 0]` from "3.10.0"; `nil` unless every dot-separated part is plain digits — a tag
    /// like "beta" is not guessed at.
    private static func numericParts(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(part) else { return nil }
            numbers.append(number)
        }
        return numbers.isEmpty ? nil : numbers
    }
}

/// The one network call behind the button, apart from the decisions above that the tests check.
enum UpdateCheckRequest {

    static func latest(currentVersion: String) async -> UpdateCheck.Outcome {
        let request = URLRequest(url: UpdateCheck.latestReleaseURL, timeoutInterval: 15)
        // No cookies and no cache: nothing about the visit stays on the Mac.
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        do {
            // The answer is the URL the redirect ended on, which arrives with the headers —
            // the page itself is not downloaded.
            let (bytes, response) = try await session.bytes(for: request)
            bytes.task.cancel()
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return .failed
            }
            return UpdateCheck.outcome(currentVersion: currentVersion, finalURL: http.url)
        } catch {
            return .failed
        }
    }
}
