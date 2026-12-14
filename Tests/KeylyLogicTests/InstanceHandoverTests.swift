import Foundation
import Testing
@testable import KeylyLogic

/// Who keeps running when a launch finds another Keyly: an older release gives way to the new
/// one, everything else keeps the lower-pid rule, and a Debug build never takes anything over.
struct InstanceHandoverTests {

    private func release(_ pid: Int32, _ short: String, _ build: String) -> InstanceHandover.Copy {
        .init(pid: pid, isRelease: true, version: .init(short: short, build: build))
    }

    private func v(_ short: String, _ build: String) -> InstanceHandover.Version {
        InstanceHandover.Version(short: short, build: build)
    }

    private func debug(_ pid: Int32, _ short: String, _ build: String) -> InstanceHandover.Copy {
        .init(pid: pid, isRelease: false, version: .init(short: short, build: build))
    }

    /// Updating from 3.0.2 with the old copy still in the menu bar: the new one takes over.
    @Test func olderReleaseIsReplaced() {
        let decision = InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                               others: [release(100, "3.0.2", "9")])
        #expect(decision == .replace(pids: [100]))
    }

    /// Same marketing version, older build: replaced too.
    @Test func olderBuildOfSameVersionIsReplaced() {
        let decision = InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                               others: [release(100, "3.1.0", "11")])
        #expect(decision == .replace(pids: [100]))
    }

    /// The same build launched again: the running copy stays and this launch quits, as before.
    @Test func sameBuildKeepsTheRunningCopy() {
        let decision = InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                               others: [release(100, "3.1.0", "12")])
        #expect(decision == .handOver(to: 100))
    }

    /// Opening an old copy while a newer one runs never quits the newer one.
    @Test func newerRunningCopyStays() {
        let decision = InstanceHandover.decide(me: release(200, "3.0.2", "9"),
                                               others: [release(100, "3.1.0", "12")])
        #expect(decision == .handOver(to: 100))
        // A newer build with a lower build number in a later marketing version is still newer.
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                        others: [release(100, "3.2.0", "1")]) == .handOver(to: 100))
    }

    /// Two copies started at once: the lower pid stays, whichever launch asks.
    @Test func lowerPidWinsBetweenEqualCopies() {
        #expect(InstanceHandover.decide(me: release(100, "3.1.0", "12"),
                                        others: [release(200, "3.1.0", "12")]) == .proceed)
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                        others: [release(100, "3.1.0", "12")]) == .handOver(to: 100))
    }

    @Test func aloneProceeds() {
        #expect(InstanceHandover.decide(me: release(100, "3.1.0", "12"), others: []) == .proceed)
    }

    /// A Debug build lives under its own id with its own settings: it never quits the user's
    /// copy, however old, and the release never quits a Debug build by version.
    @Test func debugBuildIsNeverReplacedNorReplaces() {
        #expect(InstanceHandover.decide(me: debug(200, "3.1.0", "12"),
                                        others: [release(100, "3.0.2", "9")]) == .handOver(to: 100))
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"),
                                        others: [debug(100, "3.0.2", "9")]) == .handOver(to: 100))
        #expect(InstanceHandover.decide(me: release(100, "3.1.0", "12"),
                                        others: [debug(200, "3.0.2", "9")]) == .proceed)
    }

    /// An older release AND an older-pid Debug build: the Debug build keeps its place, so nothing
    /// is quit and this launch hands over.
    @Test func remainingKeeperWinsOverReplacing() {
        let decision = InstanceHandover.decide(me: release(300, "3.1.0", "12"),
                                               others: [release(200, "3.0.2", "9"), debug(100, "3.1.0", "12")])
        #expect(decision == .handOver(to: 100))
    }

    /// When a version can't be read, nobody is called older.
    @Test func unknownVersionIsNotOlder() {
        let unknown = InstanceHandover.Copy(pid: 100, isRelease: true, version: nil)
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [unknown])
                == .handOver(to: 100))
        #expect(!InstanceHandover.isOlder(v("beta", "1"), than: v("3.1.0", "12")))
        #expect(!InstanceHandover.isOlder(v("3.1.0", "11"), than: v("beta", "12")))
        // Same marketing version, unreadable build number: not older.
        #expect(!InstanceHandover.isOlder(v("3.1.0", ""), than: v("3.1.0", "12")))
    }

    /// Versions compare as numbers part by part; "3.1" equals "3.1.0", so the build decides.
    @Test func versionsCompareAsNumbers() {
        #expect(InstanceHandover.isOlder(v("3.9", "50"), than: v("3.10", "1")))
        #expect(!InstanceHandover.isOlder(v("3.10", "1"), than: v("3.9", "50")))
        #expect(InstanceHandover.isOlder(v("3.1", "11"), than: v("3.1.0", "12")))
        #expect(!InstanceHandover.isOlder(v("3.1.0", "12"), than: v("3.1", "12")))
    }

    // MARK: - Bundle replaced on disk while the copy runs

    private let started = Date(timeIntervalSince1970: 1_800_000_000)

    /// A running release whose Info.plist on disk reads `short`/`build` and last changed `changed`.
    private func running(_ pid: Int32, _ short: String, _ build: String,
                         launched: Date?, changed: Date?) -> InstanceHandover.Copy {
        .init(pid: pid, isRelease: true, version: .init(short: short, build: build),
              launched: launched, infoPlistChanged: changed)
    }

    /// The old copy keeps running while the new one is put over it on disk: its Info.plist now
    /// reads the new version, but the version running is unknown, so it is replaced.
    @Test func copyReplacedOnDiskAfterLaunchIsReplaced() {
        let old = running(100, "3.1.0", "12", launched: started, changed: started.addingTimeInterval(60))
        #expect(old.isReplacedOnDisk)
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [old]) == .replace(pids: [100]))
        // Even when the version on disk reads newer than this launch.
        let ahead = running(100, "3.2.0", "1", launched: started, changed: started.addingTimeInterval(60))
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [ahead]) == .replace(pids: [100]))
    }

    /// Info.plist last changed before (or as) the copy started: the version on disk is the one
    /// running, and the version rule decides as before.
    @Test func copyNotChangedSinceLaunchKeepsTheVersionRule() {
        for changed in [started.addingTimeInterval(-60), started] {
            let same = running(100, "3.1.0", "12", launched: started, changed: changed)
            #expect(!same.isReplacedOnDisk)
            #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [same]) == .handOver(to: 100))
            let older = running(100, "3.0.2", "9", launched: started, changed: changed)
            #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [older]) == .replace(pids: [100]))
        }
    }

    /// Without the launch date (or the Info.plist date) nothing is known about a replacement:
    /// the version rule decides as before.
    @Test func unknownDatesKeepTheVersionRule() {
        let noLaunch = running(100, "3.1.0", "12", launched: nil, changed: started)
        #expect(!noLaunch.isReplacedOnDisk)
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [noLaunch]) == .handOver(to: 100))
        let noPlistDate = running(100, "3.1.0", "12", launched: started, changed: nil)
        #expect(!noPlistDate.isReplacedOnDisk)
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [noPlistDate]) == .handOver(to: 100))
    }

    /// A replacement on disk only counts between releases: a Debug build neither takes over a
    /// replaced release nor is taken over when its own bundle is rebuilt.
    @Test func replacedOnDiskStaysBetweenReleases() {
        let replaced = running(100, "3.1.0", "12", launched: started, changed: started.addingTimeInterval(60))
        #expect(InstanceHandover.decide(me: debug(200, "3.1.0", "12"), others: [replaced]) == .handOver(to: 100))
        let rebuiltDebug = InstanceHandover.Copy(pid: 100, isRelease: false, version: v("3.1.0", "12"),
                                                 launched: started, infoPlistChanged: started.addingTimeInterval(60))
        #expect(InstanceHandover.decide(me: release(200, "3.1.0", "12"), others: [rebuiltDebug]) == .handOver(to: 100))
    }
}
