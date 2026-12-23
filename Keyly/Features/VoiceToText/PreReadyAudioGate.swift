import Foundation

/// Holds microphone audio until the server has confirmed the session settings, then lets it through
/// in order. Pure, so the order is covered by a test.
///
/// WHY. The microphone starts together with the connection, and the settings are confirmed about a
/// second later. Audio sent before that is recognized without them: the language picked in Keyly did
/// not reach the first words. Measured on one recording, Russian picked: sent early — the start
/// garbled 4 times of 4, held until the confirmation — right 6 of 6. With "Auto" the same recording
/// is garbled either way, on the old `gpt-realtime-2` channel too: that is the model guessing.
struct PreReadyAudioGate {
    private(set) var isOpen = false
    private var pending: [Data] = []

    /// What to send right now: nothing while the settings are unconfirmed.
    mutating func offer(_ chunk: Data) -> [Data] {
        guard !isOpen else { return [chunk] }
        pending.append(chunk)
        return []
    }

    /// The settings are confirmed: everything held so far, oldest first.
    mutating func open() -> [Data] {
        isOpen = true
        defer { pending = [] }
        return pending
    }
}
