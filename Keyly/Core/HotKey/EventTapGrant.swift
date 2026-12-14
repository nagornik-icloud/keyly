import CoreGraphics
import Foundation

/// What the system actually delivers to our key tap, as opposed to what we asked for.
///
/// The tap can exist and be enabled while macOS quietly strips key presses from it. When Keyly is
/// listed in Input Monitoring but the entry is switched off or was granted to an older build whose
/// code requirement no longer matches, WindowServer refuses "listen to input" and drops keyDown from
/// the tap's mask, keeping only the media keys. `tapIsEnabled` still says yes, Accessibility is
/// still granted, and no hotkey without a modifier fires. Measured 14.12.2026 on macOS 27: requested
/// 0x4400 (keyDown + system-defined), granted 0x4000.
enum EventTapGrant {

    private static let keyDownBit = CGEventMask(1) << CGEventType.keyDown.rawValue

    /// Of the masks the system granted to this process's key taps, does none still carry key presses?
    /// `nil` when no such tap is listed: there is nothing to judge, and "no tap" is a different alarm.
    static func keysStripped(grantedMasks: [CGEventMask]) -> Bool? {
        guard !grantedMasks.isEmpty else { return nil }
        return !grantedMasks.contains { $0 & keyDownBit != 0 }
    }

    /// Masks the system granted to this process's enabled active taps at the HID point. Every such
    /// tap of Keyly (the hotkey tap, the hotkey recorder) asks for keyDown, so a mask without it was
    /// cut by the system.
    static func grantedHIDMasks(pid: pid_t = getpid()) -> [CGEventMask] {
        var count: UInt32 = 0
        guard CGGetEventTapList(0, nil, &count) == .success, count > 0 else { return [] }
        var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
        guard CGGetEventTapList(count, &list, &count) == .success else { return [] }
        return list.prefix(Int(count))
            .filter { $0.tappingProcess == pid && $0.tapPoint == .cghidEventTap
                && $0.options == .defaultTap && $0.enabled }
            .map(\.eventsOfInterest)
    }
}
