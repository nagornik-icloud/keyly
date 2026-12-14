import Testing
import Foundation
@testable import KeylyLogic

/// A failed transcription must not resend the user's audio pointlessly: a bad request
/// (format, size, model) fails the same way on every key, so it must stop.
@Suite("Transcription failure policy")
struct TranscriptionFailureTests {
    @Test("Network and server trouble: retry and try other keys")
    func transient() {
        #expect(TranscriptionFailure.classify(URLError(.timedOut)) == .transient)
        for code in [408, 429, 500, 503] {
            #expect(TranscriptionFailure.classify(NSError(domain: "x", code: code)) == .transient, "\(code)")
        }
    }

    @Test("Key problems: move to the next key, no repeat on the same one")
    func keySpecific() {
        for code in [401, 403] {
            #expect(TranscriptionFailure.classify(NSError(domain: "x", code: code)) == .keySpecific, "\(code)")
        }
    }

    @Test("A key saved under the wrong provider: move to the next key, it never left the machine")
    func wrongProviderKey() {
        #expect(TranscriptionFailure.classify(APIKeyError.otherProvider(name: "Anthropic")) == .keySpecific)
    }

    @Test("Bad request: stop, do not send the audio to other keys")
    func request() {
        for code in [400, 404, 413] {
            #expect(TranscriptionFailure.classify(NSError(domain: "x", code: code)) == .badRequest, "\(code)")
        }
    }
}

/// What the person is told. The voice try-out used to say "Nothing was heard — check the
/// microphone" for every cloud failure; now it reads the same verdict as the dictation toasts.
@Suite("Transcription failure — what to tell")
struct TranscriptionFailureReasonTests {
    private func http(_ code: Int, _ body: String = "") -> NSError {
        NSError(domain: "OpenAI", code: code, userInfo: [NSLocalizedDescriptionKey: body])
    }

    @Test("Ключ, сеть, деньги — каждая своей причиной, а не «не расслышал»")
    func keyNetworkMoney() {
        #expect(TranscriptionFailureReason.of(http(401, #"{"error":{"code":"invalid_api_key"}}"#)) == .key)
        #expect(TranscriptionFailureReason.of(URLError(.notConnectedToInternet)) == .offline)
        #expect(TranscriptionFailureReason.of(URLError(.timedOut)) == .timeout)
        #expect(TranscriptionFailureReason.of(URLError(.cannotFindHost)) == .network)
        let noMoney = http(429, #"{"error":{"message":"You exceeded your current quota","type":"insufficient_quota","code":"insufficient_quota"}}"#)
        #expect(TranscriptionFailureReason.of(noMoney) == .quota, "пустой баланс — не «лимит запросов»")
        #expect(TranscriptionFailureReason.of(http(429, #"{"error":{"code":"rate_limit_exceeded"}}"#)) == .rateLimit)
    }

    @Test("Свой отказ («все ключи перепробованы») показывается своим текстом, а не «непонятный ответ»")
    func ownRefusalKeepsItsText() {
        let own = NSError(domain: "VoiceToText", code: -1, userInfo: [NSLocalizedDescriptionKey: "Все ключи перепробованы."])
        #expect(TranscriptionFailureReason.of(own) == .ownMessage("Все ключи перепробованы."))
        // The same code from the provider's side is still "unexpected response".
        #expect(TranscriptionFailureReason.of(http(-1)) == .badResponse)
    }

    @Test("Ключ другого провайдера назван по имени")
    func otherProviderNamed() {
        #expect(TranscriptionFailureReason.of(APIKeyError.otherProvider(name: "Anthropic")) == .otherProvider("Anthropic"))
    }
}
