import Foundation

/// Which apps Keyly itself switched into accessibility mode — and so which it switches back.
///
/// Why a ledger. The switch `AXTreeWaker` writes puts Chrome into its full screen-reader mode
/// (Electron apps into theirs): every change of a page is mirrored into an accessibility tree,
/// which slows heavy pages, and window managers that watch the flag slow down with it. Written and
/// never cleared, that cost outlived a pause, the Settings switch and even Keyly itself.
///
/// But the same flag is how VoiceOver (or the app on its own) asks for the tree, and clearing a
/// flag Keyly did not set would leave a person without a working screen reader in Chrome or Slack.
/// So the value is read BEFORE writing: "already on" is someone else's and is never touched; only
/// what Keyly wrote is cleared.
///
/// Also owns the per-process visit bookkeeping, so the whole decision is one pure type, tested in
/// the logic package; `AXTreeWaker` only reads, writes and reports results here.
struct AXWakeLedger {

    /// The two switches, one per family of apps (`AppAnatomy`).
    enum Flag: String, Equatable {
        /// Chromium browsers listen only to the VoiceOver switch.
        case enhancedUserInterface = "AXEnhancedUserInterface"
        /// Electron apps honor their own switch.
        case manualAccessibility = "AXManualAccessibility"

        /// Nil — the app is never woken: AppKit reacts to the VoiceOver switch by turning window
        /// animations off, and the VS Code family gains nothing from it (see `AXTreeWaker`).
        static func `for`(_ kind: AppAnatomy.Kind) -> Flag? {
            switch kind {
            case .chromiumBrowser:      return .enhancedUserInterface
            case .electron:             return .manualAccessibility
            case .vscodeFamily, .other: return nil
            }
        }
    }

    struct Entry: Equatable {
        let pid: pid_t
        let flag: Flag
    }

    /// What is kept on disk between runs. In memory alone the ledger died with a Keyly that ended
    /// without `applicationWillTerminate` (killed, crashed, stopped from Xcode): the flags stayed
    /// on, and the next Keyly read them as someone else's and never cleared them. The launch date
    /// tells the same process from a new one that got a recycled pid.
    struct Record: Codable, Equatable {
        let pid: Int32
        let flag: String
        let launch: Double
    }

    enum Step: Equatable {
        /// The flag is off, or the app can't report it (Electron before electron/electron#38102
        /// can't read its switch back): write `true`.
        case write
        /// It was on before Keyly wrote anything — VoiceOver, another assistive app, the app
        /// itself. Not written, and never cleared.
        case notOurs
        /// On, and Keyly is the one who turned it on (an earlier write that timed out but landed,
        /// or a clear that failed). Nothing to write; still cleared later.
        case alreadyOn
    }

    /// A freshly launched app may not have its accessibility server up yet, so a failed write is
    /// retried on the next activation — but not endlessly: Electron before electron/electron#38102
    /// reports a failure even when the switch worked.
    static let maxAttempts = 3

    /// Written at least once, failed writes included: a timed-out message is still delivered once
    /// the app is free, and old Electron reports success as a failure. Clearing a flag that ended
    /// up off costs one message; leaving one that landed is exactly the cost this type removes.
    private var owned: [pid_t: Flag] = [:]
    /// Nothing more to do with the process until the next clear round: woken, not ours, not a
    /// Chromium/Electron app, or out of attempts.
    private var settled: Set<pid_t> = []
    private var failures: [pid_t: Int] = [:]

    func needsVisit(_ pid: pid_t) -> Bool { !settled.contains(pid) }

    /// AppKit, SwiftUI, the VS Code family: nothing to write.
    mutating func notWakeable(_ pid: pid_t) { settled.insert(pid) }

    /// `current` — the flag read right before writing; nil when the app did not answer.
    mutating func step(pid: pid_t, current: Bool?) -> Step {
        guard current == true else { return .write }
        settled.insert(pid)
        return owned[pid] == nil ? .notOurs : .alreadyOn
    }

    mutating func wrote(_ flag: Flag, pid: pid_t, succeeded: Bool) {
        owned[pid] = flag
        if succeeded {
            settled.insert(pid)
            failures[pid] = nil
            return
        }
        let count = (failures[pid] ?? 0) + 1
        failures[pid] = count
        if count >= Self.maxAttempts { settled.insert(pid) }
    }

    /// What to switch back now (pause, the Settings switch turned off, quit, a lost permission).
    /// Nothing while VoiceOver runs: it reads apps through the very same flag, and clearing it
    /// would switch the screen reader off in them. The records stay for a later round.
    func toClear(screenReaderRunning: Bool) -> [Entry] {
        guard !screenReaderRunning else { return [] }
        return ownedEntries
    }

    /// Everything Keyly holds switched on — what is written to disk.
    var ownedEntries: [Entry] {
        owned.map { Entry(pid: $0.key, flag: $0.value) }.sorted { $0.pid < $1.pid }
    }

    /// Records an earlier run left behind whose process still runs — the same launch, not a new
    /// app on a recycled pid. `launchDate` — the running process's launch date, nil when gone.
    static func survivors(of records: [Record], launchDate: (pid_t) -> Double?) -> [Entry] {
        records.compactMap { record in
            guard let flag = Flag(rawValue: record.flag),
                  let launch = launchDate(record.pid),
                  abs(launch - record.launch) < 1 else { return nil }
            return Entry(pid: record.pid, flag: flag)
        }
    }

    /// Takes over what an earlier run switched on: cleared like anything this run wrote, and an
    /// "already on" read of it is ours, not someone else's.
    mutating func adopt(_ entries: [Entry]) {
        for entry in entries { owned[entry.pid] = entry.flag }
    }

    /// A failed clear keeps the record: the next round (or quit) tries again.
    mutating func cleared(_ pid: pid_t, succeeded: Bool) {
        if succeeded { owned[pid] = nil }
    }

    /// After a clear round every app is looked at afresh on its next activation — re-woken if
    /// waking is wanted again, its flag read again (it may have changed hands meanwhile).
    mutating func startOver() {
        settled.removeAll()
        failures.removeAll()
    }

    /// The process quit: its flag went with it, and a relaunch may reuse the pid.
    mutating func processEnded(_ pid: pid_t) {
        owned[pid] = nil
        settled.remove(pid)
        failures[pid] = nil
    }
}
