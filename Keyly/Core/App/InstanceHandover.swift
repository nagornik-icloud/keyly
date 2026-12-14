import Foundation

/// Which copy of Keyly keeps running when a launch finds others — a PURE decision over facts the
/// guard collects (`SingleInstanceGuard`).
///
/// Two copies would grab the same global hotkeys, so exactly one may stay. Between copies of the
/// same version the one with the lower pid stays, so two copies started at once still leave one.
/// A newly launched release that finds an OLDER release running replaces it instead: someone who
/// updates and opens the new version while the old one is still in the menu bar would otherwise
/// see nothing happen and keep working in the old version. A running release whose bundle was
/// replaced on disk after it started counts as older too: its Info.plist on disk describes the
/// new version, and the version actually running is unknown.
enum InstanceHandover {

    struct Version: Equatable, Sendable {
        /// `CFBundleShortVersionString`, e.g. "3.1.0".
        let short: String
        /// `CFBundleVersion`, e.g. "12".
        let build: String
    }

    struct Copy: Equatable, Sendable {
        let pid: Int32
        /// Runs under the release id. A Debug build has its own id and its own settings: it never
        /// replaces the user's copy and is never replaced by one.
        let isRelease: Bool
        /// Read from the copy's Info.plist on disk. `nil` when it could not be read: such a copy
        /// is never called older by version.
        let version: Version?
        /// When the copy started; `nil` when the system doesn't know.
        let launched: Date?
        /// When the copy's Info.plist on disk last changed; `nil` when it could not be read.
        let infoPlistChanged: Date?

        init(pid: Int32, isRelease: Bool, version: Version?,
             launched: Date? = nil, infoPlistChanged: Date? = nil) {
            self.pid = pid
            self.isRelease = isRelease
            self.version = version
            self.launched = launched
            self.infoPlistChanged = infoPlistChanged
        }

        /// The bundle on disk changed after this copy started, so `version` may not be the one
        /// running. Either date unknown — not replaced: when in doubt, nothing is quit.
        var isReplacedOnDisk: Bool {
            guard let launched, let infoPlistChanged else { return false }
            return infoPlistChanged > launched
        }
    }

    enum Decision: Equatable, Sendable {
        /// No other copy should stay: this launch goes on.
        case proceed
        /// Older releases are running: ask them to quit, then this launch goes on.
        case replace(pids: [Int32])
        /// Another copy keeps running: bring it forward, and this launch quits.
        case handOver(to: Int32)
    }

    static func decide(me: Copy, others: [Copy]) -> Decision {
        let older = me.isRelease
            ? others.filter { $0.isRelease && ($0.isReplacedOnDisk || isOlder($0.version, than: me.version)) }
            : []
        let staying = others.filter { !older.contains($0) }
        if let keeper = staying.min(by: { $0.pid < $1.pid }), keeper.pid < me.pid {
            return .handOver(to: keeper.pid)
        }
        return older.isEmpty ? .proceed : .replace(pids: older.map(\.pid).sorted())
    }

    /// Older by the marketing version first, then — with the same marketing version — by the
    /// build number. Both compared as numbers part by part (3.10 is later than 3.9).
    /// An unknown version on either side is not older: when in doubt, nothing is quit.
    static func isOlder(_ version: Version?, than mine: Version?) -> Bool {
        guard let version, let mine else { return false }
        if UpdateCheck.isNewer(mine.short, than: version.short) { return true }
        guard isSameVersion(version.short, mine.short) else { return false }
        return UpdateCheck.isNewer(mine.build, than: version.build)
    }

    /// "3.1" and "3.1.0" are the same version; text that is not a version is never "the same".
    private static func isSameVersion(_ a: String, _ b: String) -> Bool {
        // `isNewer` is false both ways for equal versions AND for unreadable ones. A readable
        // version is always older than itself with ".1" appended; an unreadable one is not.
        let readable = UpdateCheck.isNewer(a + ".1", than: a) && UpdateCheck.isNewer(b + ".1", than: b)
        return readable && !UpdateCheck.isNewer(a, than: b) && !UpdateCheck.isNewer(b, than: a)
    }
}
