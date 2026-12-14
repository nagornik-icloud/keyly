import Foundation
import Testing
@testable import KeylyLogic

/// A LIVE call to the Anthropic API with the same request body the app sends — for every model in
/// the picker (model names drift: one dead name in the list already shipped once).
///
/// SKIPPED by default: `swift test` runs in the pre-commit hook, and a network test there would
/// cost money and fail without a network. Run by hand:
///
///     KEYLY_LIVE_ANTHROPIC=1 ANTHROPIC_API_KEY=… swift test --filter AnthropicLiveTests
///
/// Three short typo fixes ≈ $0.02 at the prices in `ModelPricing`.
@Suite(.enabled(if: AnthropicLiveSwitch.isEnabled,
                "живой вызов API: нужны KEYLY_LIVE_ANTHROPIC=1 и ANTHROPIC_API_KEY в окружении"))
struct AnthropicLiveTests {

    private static var apiKey: String { ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? "" }

    @Test("Короткая правка опечатки на каждой модели из списка",
          arguments: ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5"])
    func fixesTypo(model: String) async throws {
        let input = "превет, как дила?"
        let started = Date()
        let answer = try await AnthropicClient.complete(
            systemPrompt: ErrorFixPrompt.text(for: .spelling, isFragment: true),
            userText: PromptGuardrails.fenced(input),
            model: model, apiKey: Self.apiKey)
        let clean = PromptGuardrails.unfenced(answer).trimmingCharacters(in: .whitespacesAndNewlines)
        let seconds = Date().timeIntervalSince(started)
        // The answer is printed (not the key): the time per model is what the report needs.
        print("[live] \(model): \(String(format: "%.1f", seconds)) с → «\(clean)»")
        #expect(clean.lowercased().contains("привет"), "\(model): опечатка не исправлена — «\(clean)»")
        #expect(clean.lowercased().contains("дела"), "\(model): опечатка не исправлена — «\(clean)»")
        // The edit must stay an edit, not become an answer to the question.
        #expect(TextPolishGuard.judge(input: input, output: clean, strictness: .spellingOnly) == .passed,
                "\(model): страж счёл ответ ответом, а не правкой — «\(clean)»")
    }
}

/// Outside the suite: a suite trait can't read a property of the suite itself.
enum AnthropicLiveSwitch {
    static var isEnabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["KEYLY_LIVE_ANTHROPIC"] == "1" && !(env["ANTHROPIC_API_KEY"] ?? "").isEmpty
    }
}
