import AppKit

/// Two copies of Keyly would both grab the same global hotkeys and fight over the clipboard.
enum SingleInstanceGuard {
    /// Quits a still-running pre-rename copy and waits for it to exit, so that settings it
    /// saves on quit are on disk before they are migrated. Force-quits after `timeout`.
    static func quitLegacyCopies(timeout: TimeInterval = 3) {
        // A Debug build must never quit the user's running copy.
        guard !AppRunMode.isToolRun, AppIdentity.isReleaseIdentity else { return }
        let legacy = NSRunningApplication.runningApplications(withBundleIdentifier: AppIdentity.legacyBundleID)
        guard !legacy.isEmpty else { return }
        Log.warn(.app, "Pre-rename copy is running (\(legacy.count)) — asking it to quit")
        quit(legacy, timeout: timeout, what: "Pre-rename copy")
    }

    /// Returns false when another copy should keep running: it is brought to the front and this
    /// launch should quit. Who stays is decided by `InstanceHandover`: an older release running
    /// is asked to quit and this launch goes on (unless it is still alive after a force quit);
    /// otherwise the copy with the lower pid stays.
    static func claim() -> Bool {
        guard !AppRunMode.isToolRun else { return true }
        quitLegacyCopies()
        let me = NSRunningApplication.current
        // Release and Debug have different ids but grab the same global hotkeys: a word would be
        // switched twice (i.e. back) and a snippet inserted twice. So both ids count as "Keyly".
        let ids = [AppIdentity.bundleID, AppIdentity.debugBundleID]
        let others = ids.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
            .filter { $0 != me && !$0.isTerminated }
        let mine = InstanceHandover.Copy(pid: me.processIdentifier,
                                         isRelease: AppIdentity.isReleaseIdentity,
                                         version: version(of: Bundle.main.infoDictionary))
        switch InstanceHandover.decide(me: mine, others: others.map { copy(of: $0) }) {
        case .proceed:
            return true
        case .replace(let pids):
            let older = others.filter { pids.contains($0.processIdentifier) }
            Log.warn(.app, "An older Keyly is running (pid \(pids)) — asking it to quit and taking over")
            quit(older, timeout: 3, what: "Older Keyly")
            // A copy that outlived even the force quit still holds the hotkeys, and this launch
            // would fail to register them: better the old copy alone than two half-working ones.
            guard let survivor = older.first(where: { !$0.isTerminated }) else { return true }
            Log.error(.app, "Older Keyly (pid \(survivor.processIdentifier)) is still running — handing over and quitting")
            survivor.activate()
            return false
        case .handOver(let pid):
            Log.warn(.app, "Another Keyly is running (pid \(pid)) — handing over and quitting")
            others.first { $0.processIdentifier == pid }?.activate()
            return false
        }
    }

    private static func copy(of app: NSRunningApplication) -> InstanceHandover.Copy {
        // Read from the copy's own bundle on disk: `Bundle(url:)` may hand back a cached bundle.
        let infoURL = app.bundleURL?.appendingPathComponent("Contents/Info.plist")
        let info = infoURL.flatMap { NSDictionary(contentsOf: $0) as? [String: Any] }
        return InstanceHandover.Copy(pid: app.processIdentifier,
                                     isRelease: app.bundleIdentifier == AppIdentity.bundleID,
                                     version: version(of: info),
                                     launched: app.launchDate,
                                     infoPlistChanged: infoURL.flatMap(statusChangeDate(of:)))
    }

    /// The file's status-change time (ctime), not its modification time: a copy that keeps file
    /// dates (Finder from a disk image, `ditto`, unzip) carries the modification time of the build,
    /// which can be earlier than the launch of the copy it replaces. The status-change time is
    /// always set by the copy itself.
    private static func statusChangeDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.attributeModificationDateKey]))?.attributeModificationDate
    }

    private static func version(of info: [String: Any]?) -> InstanceHandover.Version? {
        guard let short = info?["CFBundleShortVersionString"] as? String else { return nil }
        return InstanceHandover.Version(short: short, build: info?["CFBundleVersion"] as? String ?? "")
    }

    /// Asks each app to quit and waits up to `timeout`; whatever is still running is force-quit,
    /// so two copies never hold the same hotkeys.
    private static func quit(_ apps: [NSRunningApplication], timeout: TimeInterval, what: String) {
        apps.forEach { $0.terminate() }
        waitUntilTerminated(apps, timeout: timeout)
        let stuck = apps.filter { !$0.isTerminated }
        for app in stuck {
            Log.error(.app, "\(what) (pid \(app.processIdentifier)) did not quit in \(Int(timeout)) s — force quitting")
            if !app.forceTerminate() {
                Log.error(.app, "\(what) (pid \(app.processIdentifier)) could not be force quit")
            }
        }
        // A force quit only sends the signal: until the process is gone its hotkeys stay
        // registered, and registering the same ones in this launch would fail.
        waitUntilTerminated(stuck, timeout: 1)
    }

    private static func waitUntilTerminated(_ apps: [NSRunningApplication], timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while apps.contains(where: { !$0.isTerminated }), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }
}
