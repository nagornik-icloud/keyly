import ServiceManagement

/// This app's login item: switch it, read it, open the System Settings pane where macOS asks to
/// allow it. One place for the guide's switch and the Settings switch — the two copies had already
/// drifted, and neither noticed an approval macOS was still waiting for.
enum LaunchAtLogin {

    /// What the switch shows now.
    static var current: LaunchAtLoginState {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: SettingsKeys.launchAtLogin) ? .on : .off
        #else
        return .resolve(systemStatus)
        #endif
    }

    /// Switches the login item and returns what the switch shows afterwards.
    ///
    /// A Debug build never registers: it runs from DerivedData under its own id, and registered it
    /// would start at login next to the installed Keyly (the same guard as `LaunchAtLoginSync`).
    static func set(_ enabled: Bool) -> LaunchAtLoginState {
        #if DEBUG
        Log.info(.app, "Автозапуск в отладочной сборке не регистрируется")
        return enabled ? .on : .off
        #else
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Not the verdict: with Keyly switched off in System Settings `register()` fails AND the
            // item is left waiting for approval — the status below says which.
            Log.warn(.app, "Автозапуск не изменён: \(LogSanitizer.sanitize(error.localizedDescription))")
        }
        return .resolve(systemStatus)
        #endif
    }

    /// System Settings → General → Login Items, where the waiting approval is given.
    static func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }

    #if !DEBUG
    private static var systemStatus: LaunchAtLoginState.SystemStatus {
        switch SMAppService.mainApp.status {
        case .enabled:          return .enabled
        case .requiresApproval: return .requiresApproval
        case .notFound:         return .notFound
        case .notRegistered:    return .notRegistered
        @unknown default:       return .notRegistered
        }
    }
    #endif
}
