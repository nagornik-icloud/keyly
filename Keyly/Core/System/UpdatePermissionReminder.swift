import Foundation

/// Whether to tell the person "Keyly was updated — macOS reset the permission".
///
/// After an update macOS keeps Keyly ticked in Accessibility and Input Monitoring but stops
/// honouring the grant: it belongs to the old build. The permission shade and the dead-tap row
/// say so in their first line only when the launch really follows an update AND a grant is
/// missing right now — an updated Keyly that works needs no reminder.
///
/// Main-actor state: written once at start (`recordLaunch`), read by the window afterwards.
@MainActor
enum UpdatePermissionReminder {
    /// The version the PREVIOUS launch recorded; `nil` — a fresh install, or a build from before
    /// launches were recorded.
    private(set) static var previousLaunchedVersion: String?
    /// Whether this launch follows an update — decided once, in `recordLaunch`.
    private(set) static var launchedAfterUpdate = false

    /// Decides whether this launch follows an update, then records this launch's version.
    static func recordLaunch(
        defaults: UserDefaults = .standard,
        currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    ) {
        previousLaunchedVersion = defaults.string(forKey: SettingsKeys.lastLaunchedVersion)
        // Decided here and kept for the session: the fallback reads the "What's new" version, and
        // closing that card (it stores the current version) before access is granted must not
        // take the reminder away.
        launchedAfterUpdate = isUpdate(previousLaunched: previousLaunchedVersion,
                                       seenVersion: defaults.string(forKey: SettingsKeys.seenVersion),
                                       currentVersion: currentVersion)
        defaults.set(currentVersion, forKey: SettingsKeys.lastLaunchedVersion)
    }

    /// The launch follows an update: the previous launch ran another version.
    ///
    /// Builds before 3.1.0 recorded no launches. For the first update from one of them the
    /// version whose "What's new" was last seen stands in — the next-best memory of what ran
    /// before. Neither known — a fresh install, not an update.
    static func isUpdate(previousLaunched: String?, seenVersion: String?, currentVersion: String) -> Bool {
        guard !currentVersion.isEmpty else { return false }
        if let previous = previousLaunched, !previous.isEmpty { return previous != currentVersion }
        guard let seen = seenVersion.map(marketingVersion), !seen.isEmpty else { return false }
        return seen != currentVersion
    }

    /// The reminder is shown: the launch follows an update, and Accessibility or Input Monitoring
    /// is missing now.
    static func shouldRemind(launchedAfterUpdate: Bool, hasAccessibility: Bool,
                             hasInputMonitoring: Bool) -> Bool {
        launchedAfterUpdate && (!hasAccessibility || !hasInputMonitoring)
    }

    /// "3.0.2" from the form "What's new" stores, "v3.0.2 (10)"; a bare "3.0.2" stays as it is.
    private static func marketingVersion(_ stored: String) -> String {
        let version = stored.split(separator: " ").first.map(String.init) ?? ""
        return version.first == "v" ? String(version.dropFirst()) : version
    }
}
