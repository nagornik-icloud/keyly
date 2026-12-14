import Testing
import Foundation
@testable import KeylyLogic

/// A recognition toast leads where its cause is fixed, not to the voice screen for everything.
@Suite struct RecognitionFixRouteTests {

    private func http(_ code: Int, _ text: String = "") -> NSError {
        NSError(domain: "x", code: code, userInfo: [NSLocalizedDescriptionKey: text])
    }

    /// Refused key, key of another provider, out of money, request limit — another key helps.
    @Test func ключВедётКСтрокамКлючей() {
        #expect(RecognitionFixRoute.place(for: http(401)) == .keys)
        #expect(RecognitionFixRoute.place(for: http(403)) == .keys)
        #expect(RecognitionFixRoute.place(for: APIKeyError.otherProvider(name: "Anthropic")) == .keys)
        #expect(RecognitionFixRoute.place(for: http(429, #"{"error":{"code":"insufficient_quota"}}"#)) == .keys)
        #expect(RecognitionFixRoute.place(for: http(429)) == .keys)
    }

    /// Our own refusals ("Anthropic does not recognise speech", "all keys tried") are about the key.
    @Test func свойОтказВедётКСтрокамКлючей() {
        let own = NSError(domain: "VoiceToText", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Все ключи перепробованы."])
        #expect(RecognitionFixRoute.place(for: own) == .keys)
    }

    /// The model is unavailable or the request was refused — the method and model are on top.
    @Test func модельВедётНаверхЭкрана() {
        #expect(RecognitionFixRoute.place(for: http(404)) == .model)
        #expect(RecognitionFixRoute.place(for: http(400)) == .model)
    }

    /// Network and service: nothing on a Keyly screen changes them — the click only closes.
    @Test func сетьНикудаНеВедёт() {
        #expect(RecognitionFixRoute.place(for: URLError(.notConnectedToInternet)) == .nowhere)
        #expect(RecognitionFixRoute.place(for: URLError(.timedOut)) == .nowhere)
        #expect(RecognitionFixRoute.place(for: URLError(.cannotFindHost)) == .nowhere)
        #expect(RecognitionFixRoute.place(for: http(503)) == .nowhere)
        #expect(RecognitionFixRoute.place(for: http(-1)) == .nowhere)
    }

    /// The recording itself (too long, no text) is not fixed on a screen either.
    @Test func записьНикудаНеВедёт() {
        #expect(RecognitionFixRoute.place(for: http(413)) == .nowhere)
        #expect(RecognitionFixRoute.place(for: http(-2)) == .nowhere)
    }
}
