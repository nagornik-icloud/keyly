import Foundation
import Testing
@testable import KeylyLogic

/// What the live-typing channel opens and sends first. A chat model in the address or a "realtime"
/// session type would bring back both the model OpenAI is shutting down and the thing that can
/// answer the speech instead of writing it down.
struct RealtimeTranscriptionConfigTests {

    private func session(language: String?) throws -> [String: Any] {
        let update = RealtimeTranscriptionConfig.sessionUpdate(model: "gpt-realtime-whisper", language: language)
        // Through JSON, the way the client sends it.
        let data = try JSONSerialization.data(withJSONObject: update)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["type"] as? String == "session.update")
        return try #require(json["session"] as? [String: Any])
    }

    private func input(language: String?) throws -> [String: Any] {
        let audio = try #require(try session(language: language)["audio"] as? [String: Any])
        return try #require(audio["input"] as? [String: Any])
    }

    @Test("Адрес: только расшифровка, без модели")
    func addressIsTranscriptionOnly() throws {
        let parts = try #require(URLComponents(url: RealtimeTranscriptionConfig.url, resolvingAgainstBaseURL: false))
        #expect(parts.scheme == "wss")
        #expect(parts.host == "api.openai.com")
        #expect(parts.path == "/v1/realtime")
        #expect(parts.queryItems == [URLQueryItem(name: "intent", value: "transcription")])
    }

    @Test("Сеанс — расшифровка, и модель названа только в распознавании")
    func sessionTypeIsTranscription() throws {
        let session = try session(language: "ru")
        #expect(session["type"] as? String == "transcription")
        #expect(session["model"] == nil)
    }

    @Test("Распознавание, звук и ручной стоп прежние")
    func inputIsUnchanged() throws {
        let input = try input(language: "ru")
        #expect(input["turn_detection"] is NSNull)
        let format = try #require(input["format"] as? [String: Any])
        #expect(format["type"] as? String == "audio/pcm")
        #expect(format["rate"] as? Int == 24000)
        let transcription = try #require(input["transcription"] as? [String: String])
        #expect(transcription == ["model": "gpt-realtime-whisper", "delay": "xhigh", "language": "ru"])
    }

    @Test("Авто — язык не отправляется")
    func autoSendsNoLanguage() throws {
        let transcription = try #require(try input(language: nil)["transcription"] as? [String: String])
        #expect(transcription == ["model": "gpt-realtime-whisper", "delay": "xhigh"])
    }
}
