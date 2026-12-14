import AppKit
import ApplicationServices

/// Asks Chromium browsers (Chrome, Edge, Brave) and Electron apps (Slack, Discord, Notion, Claude)
/// to build their accessibility tree.
///
/// Why. These apps keep the tree OFF until an assistive app asks for it: without it the AX focus
/// query fails or returns an empty web area, and the field check can only guess by app name — an
/// earlier attempt to work "only in a text field" failed exactly there. Once asked, they expose
/// real roles: `AXTextField` for an `<input>`, `AXWebArea` for plain page text.
///
/// Two switches, each for its own family (what the app is built on — `AppAnatomy`):
///  - Electron honors `AXManualAccessibility = true`;
///  - Chromium browsers listen only to `AXEnhancedUserInterface` (the VoiceOver switch). It is NOT
///    sent to AppKit apps: they react to it by disabling window animations.
/// The VS Code family is left alone. Waking it buys nothing: VS Code 1.139 exposes its tree without
/// any flag (editor = writable `AXTextArea`, file explorer = `AXOutlineRow`; neither flag turned on
/// screen-reader mode there — measured). But forks on older bases ask "Enable
/// accessibility support?" when they see a screen reader, and screen-reader mode brings sounds while
/// typing (microsoft/vscode#196505) — a cost with no gain. If the family answers nothing, the field
/// check falls back to the old behavior ("silent by design", `InputFieldGate.Facts.axSilentByDesign`).
///
/// Once per process: the tree stays built for the app's lifetime, repeating the call is noise.
///
/// The flag has a price — Chrome takes it for a screen reader and mirrors every page change into
/// the tree — so it is held only while it is used: pause, the Settings switch turned off, quit and
/// a lost permission clear what Keyly set, and only that (`AXWakeLedger`).
@MainActor
enum AXTreeWaker {

    /// Whom Keyly wrote to, whose flag is not ours, who is out of attempts — the pure part.
    private static var ledger = AXWakeLedger()
    private static var anatomyByBundle: [String: AppAnatomy.Kind] = [:]
    private static var observers: [NSObjectProtocol] = []

    /// A paused Keyly presses nothing, so it has no reason to keep anyone in the slow mode.
    private static var isWanted: Bool { AXTreeWakeSetting.isEnabled && !AppPause.isPaused }

    /// Wakes the frontmost app now and every app the user switches to from here on, so the tree is
    /// already built by the time a hotkey is pressed (Chrome builds it asynchronously: the first
    /// query right after the call still fails). Called again when the permission comes back.
    static func start() {
        if observers.isEmpty {
            observe()
            adoptLeftovers()
        }
        applyPolicy()
    }

    /// What an earlier Keyly switched on and never cleared (killed, crashed, stopped from Xcode):
    /// taken over, so a pause, the switch or quit clears it — and cleared right away if waking is
    /// not wanted now (`applyPolicy` runs next).
    private static func adoptLeftovers() {
        guard let data = UserDefaults.standard.data(forKey: SettingsKeys.wakeOwnedFlags),
              let records = try? JSONDecoder().decode([AXWakeLedger.Record].self, from: data) else { return }
        let alive = AXWakeLedger.survivors(of: records) { pid in
            NSRunningApplication(processIdentifier: pid)?.launchDate?.timeIntervalSince1970
        }
        ledger.adopt(alive)
        if !alive.isEmpty { Log.info(.caret, "AXTreeWaker: от прошлого запуска осталось флагов: \(alive.count)") }
        persist()
    }

    /// Mirrors the ledger to disk after every change of whom Keyly holds switched on.
    private static func persist() {
        let records = ledger.ownedEntries.compactMap { entry -> AXWakeLedger.Record? in
            guard let launch = NSRunningApplication(processIdentifier: entry.pid)?.launchDate else { return nil }
            return AXWakeLedger.Record(pid: entry.pid, flag: entry.flag.rawValue,
                                       launch: launch.timeIntervalSince1970)
        }
        if records.isEmpty {
            UserDefaults.standard.removeObject(forKey: SettingsKeys.wakeOwnedFlags)
        } else if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: SettingsKeys.wakeOwnedFlags)
        }
    }

    private static func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { wake(app) } }
        })
        // A relaunched app may get a recycled pid: forget dead ones so the new process is woken.
        observers.append(workspace.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let pid = app?.processIdentifier {
                    ledger.processEnded(pid)
                    persist()
                }
            }
        })
        for name in [AppPause.changed, AXTreeWakeSetting.changed] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { applyPolicy() }
            })
        }
    }

    /// Wanted — the frontmost app is woken now, the rest on activation; not wanted — what Keyly set
    /// is cleared.
    private static func applyPolicy() {
        guard isWanted else { releaseAll(); return }
        if let front = NSWorkspace.shared.frontmostApplication { wake(front) }
    }

    /// Also called by the field check — covers an app activated before `start()`.
    static func wake(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        // Without Accessibility trust the call fails; not settling the pid lets the next activation
        // after the permission is granted wake it.
        guard isWanted, pid != ProcessInfo.processInfo.processIdentifier, ledger.needsVisit(pid),
              AXIsProcessTrusted() else { return }
        guard let flag = AXWakeLedger.Flag.for(anatomy(of: app)) else {
            ledger.notWakeable(pid)
            return
        }
        let name = app.bundleIdentifier ?? "pid \(pid)"
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, AXRead.messagingTimeout)
        // Read before writing: a flag that is already on belongs to VoiceOver or to the app itself.
        let current = AXRead.value(element, flag.rawValue) as? Bool
        switch ledger.step(pid: pid, current: current) {
        case .write:
            break
        case .notOurs:
            Log.info(.caret, "AXTreeWaker: \(flag.rawValue) у \(name) уже включён не Keyly — не трогаю")
            return
        case .alreadyOn:
            return
        }
        let result = AXUIElementSetAttributeValue(element, flag.rawValue as CFString, kCFBooleanTrue)
        ledger.wrote(flag, pid: pid, succeeded: result == .success)
        persist()
        Log.info(.caret, "AXTreeWaker: \(flag.rawValue) у \(name) → \(result == .success ? "ok" : "\(result.rawValue)")")
    }

    /// Clears every flag Keyly set: pause, the Settings switch, quit, a lost permission. Without
    /// the permission the calls fail — the records stay, and the next round clears them (the
    /// permission back while paused or switched off, or quit).
    static func releaseAll() {
        let screenReaderRunning = NSWorkspace.shared.isVoiceOverEnabled
        let entries = ledger.toClear(screenReaderRunning: screenReaderRunning)
        var failed = 0
        for entry in entries {
            let element = AXUIElementCreateApplication(entry.pid)
            AXUIElementSetMessagingTimeout(element, AXRead.messagingTimeout)
            let result = AXUIElementSetAttributeValue(element, entry.flag.rawValue as CFString, kCFBooleanFalse)
            ledger.cleared(entry.pid, succeeded: result == .success)
            if result != .success { failed += 1 }
        }
        ledger.startOver()
        persist()
        if screenReaderRunning {
            Log.info(.caret, "AXTreeWaker: VoiceOver работает — флаги Keyly оставлены, он читает через них")
        } else if !entries.isEmpty {
            Log.info(.caret, "AXTreeWaker: снято \(entries.count - failed), не снялось \(failed)")
        }
    }

    /// The app is never woken (the VS Code family): if its focus answers nothing, that silence is
    /// expected, not a sign of "no field".
    static func isSilentByDesign(_ app: NSRunningApplication) -> Bool {
        anatomy(of: app) == .vscodeFamily
    }

    /// Cached per bundle path: reading the bundle is a few file system calls, and the field check
    /// runs on every hotkey press.
    private static func anatomy(of app: NSRunningApplication) -> AppAnatomy.Kind {
        guard let url = app.bundleURL else { return .other }
        if let known = anatomyByBundle[url.path] { return known }
        let kind = AppAnatomy.kind(ofBundleAt: url)
        anatomyByBundle[url.path] = kind
        return kind
    }
}
