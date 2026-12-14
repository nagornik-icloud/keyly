import Foundation

/// What a "launch at login" switch shows — read from what macOS says about the login item, not
/// from whether the last call succeeded: `register()` succeeds and still leaves the item waiting
/// for the person's approval in System Settings → Login Items, and nothing starts at login then.
enum LaunchAtLoginState: Equatable {
    case off
    case on
    /// Registered, but macOS waits for the person to allow it. The switch must not say "on".
    case needsApproval

    /// `SMAppService.Status`, mirrored so the rule needs no system framework.
    enum SystemStatus {
        case notRegistered, enabled, requiresApproval, notFound
    }

    static func resolve(_ status: SystemStatus) -> LaunchAtLoginState {
        switch status {
        case .enabled:                  return .on
        case .requiresApproval:         return .needsApproval
        case .notRegistered, .notFound: return .off
        }
    }

    var switchIsOn: Bool { self == .on }
}
