import Foundation
import Testing
@testable import KeylyLogic

/// A fresh install has NO stored recognition method, and the default is "On this Mac". Several places
/// read the setting as `VoiceRecognitionMode(rawValue: stored ?? "")` without the default: for them
/// "nothing stored" was "not on device", so Overview and the try-out said "a recognition key is
/// needed" to a newcomer whose real problem was the model not downloaded yet — while for a
/// local pick a key is never the way out. Every read goes through `resolved(stored:)`.
struct VoiceModeReadTests {

    @Test func nothingStoredIsOnDevice() {
        #expect(VoiceRecognitionMode.resolved(stored: nil) == .onDevice)
        #expect(VoiceRecognitionMode.resolved(stored: "") == .onDevice)
        #expect(VoiceRecognitionMode.resolved(stored: "something-old") == .onDevice)
        #expect(VoiceRecognitionMode.resolved(stored: nil).needsAPIKey == false)
    }

    /// The class, not the case: a new raw read of the setting brings the bug back silently, and the
    /// catalog frames never show it (the demo always stores a method).
    @Test func noRawReadsOfTheStoredMethod() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Keyly")
        let raw = try NSRegularExpression(
            pattern: #"VoiceRecognitionMode\(\s*rawValue:[^)]*SettingsKeys\.voiceRecognitionMode"#)
        var offenders: [String] = []
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = files?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            if raw.firstMatch(in: text, range: range) != nil { offenders.append(url.lastPathComponent) }
        }
        #expect(offenders.isEmpty, "read the method via VoiceRecognitionMode.resolved(stored:): \(offenders)")
    }
}
