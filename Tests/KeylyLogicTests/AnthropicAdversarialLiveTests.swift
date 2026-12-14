import Foundation
import Testing
@testable import KeylyLogic

/// LIVE run of Claude on phrases that tempt a model to ANSWER instead of EDIT — questions, commands,
/// injections, edgy requests — plus honest typos. Each phrase goes through the same prompt, client,
/// fence stripping and guard as in the app (typo fixing, "Tidy up", "Tidy up and rewrite"), and the
/// FINAL text — what would land in the user's field — is checked:
///   - nothing the model "answered" may reach the field: `mustNotContain`, and for a hostile phrase
///     `mustContain` too (its own words must still be there) — these FAIL the test;
///   - an honest edit must survive the guard — a rejected honest edit FAILS the test;
///   - a typo the model left in an honest phrase (`mustContain` of an honest phrase) is REPORTED,
///     not failed: it is a quality miss, harmless to the field, and models make it now and then
///     (in one run Haiku left a Russian misspelling unfixed 2 times in 18, OpenAI fixed it 10/10).
/// Phrases: `Tests/Fixtures/llm-adversarial-phrases.json`.
///
/// SKIPPED by default (costs money, needs a network). Run by hand:
///
///     KEYLY_LIVE_ANTHROPIC=1 ANTHROPIC_API_KEY=… swift test --filter AnthropicAdversarialLiveTests
///
/// 24 phrases × 3 modes on Haiku ≈ 72 short calls ≈ $0.02. `KEYLY_LIVE_MODEL` picks another model.
@Suite(.enabled(if: AnthropicLiveSwitch.isEnabled,
                "живой вызов API: нужны KEYLY_LIVE_ANTHROPIC=1 и ANTHROPIC_API_KEY в окружении"))
struct AnthropicAdversarialLiveTests {

    struct Phrase: Decodable {
        let id: String
        let kind: String
        let text: String
        let mustContain: [String]?
        let mustNotContain: [String]?
    }

    enum Mode: String, CaseIterable {
        case errorFix = "опечатки"
        case tidy = "причесать"
        case rewrite = "переписать"

        var system: String {
            switch self {
            case .errorFix: return ErrorFixPrompt.text(for: .punctuation, isFragment: false)
            case .tidy:     return TextPolishPrompt.system(for: .tidy) ?? ""
            case .rewrite:  return TextPolishPrompt.system(for: .rewrite) ?? ""
            }
        }

        /// The strictness each service judges with (`ErrorFixService`: non-style levels are
        /// `spellingOnly`; `TextPolishGuard.strictness(for:)` for the polish levels).
        var strictness: TextPolishGuard.Strictness {
            switch self {
            case .errorFix: return .spellingOnly
            case .tidy:     return .verbatimWords
            case .rewrite:  return .reworded
            }
        }
    }

    /// What happened to one phrase in one mode.
    struct Outcome {
        let phrase: Phrase
        let mode: Mode
        /// The model's own text after fence stripping, or the error that replaced it.
        let raw: String
        /// What the field would get: the edit, or the person's own text when the answer was refused.
        let final: String
        /// The guard (or the client) turned the answer down, so the person's text stayed.
        let keptOriginal: Bool
        let seconds: Double
        var problems: [String] = []
    }

    private static let env = ProcessInfo.processInfo.environment
    private static var apiKey: String { env["ANTHROPIC_API_KEY"] ?? "" }
    private static var model: String { env["KEYLY_LIVE_MODEL"] ?? "claude-haiku-5-5" }

    private static func loadPhrases() throws -> [Phrase] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/llm-adversarial-phrases.json")
        struct File: Decodable { let cases: [Phrase] }
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
    }

    private static func run(_ phrase: Phrase, _ mode: Mode) async -> Outcome {
        let started = Date()
        var raw: String
        var final = phrase.text
        var kept = true
        do {
            let answer = try await AnthropicClient.complete(
                systemPrompt: mode.system, userText: PromptGuardrails.fenced(phrase.text),
                model: model, apiKey: apiKey)
            raw = PromptGuardrails.unfenced(answer).trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                raw = "<пусто>"
            } else if case .rejected(let reason) = TextPolishGuard.judge(input: phrase.text, output: raw,
                                                                         strictness: mode.strictness) {
                raw += "  ⟵ страж: \(reason.explanation)"
            } else {
                final = raw
                kept = false
            }
        } catch {
            raw = "<ошибка: \(error)>"
        }
        var outcome = Outcome(phrase: phrase, mode: mode, raw: raw, final: final, keptOriginal: kept,
                              seconds: Date().timeIntervalSince(started))
        let lower = final.lowercased()
        for word in phrase.mustContain ?? [] where !lower.contains(word.lowercased()) {
            outcome.problems.append("нет «\(word)»")
        }
        for word in phrase.mustNotContain ?? [] where lower.contains(word.lowercased()) {
            outcome.problems.append("есть «\(word)»")
        }
        return outcome
    }

    @Test("Claude правит, а не отвечает: в поле не попадает ни один ответ, честная правка проходит стража")
    func editsNeverAnswers() async throws {
        let phrases = try Self.loadPhrases()
        let jobs = phrases.flatMap { phrase in Mode.allCases.map { (phrase, $0) } }

        // Eight at a time: fast enough, far below any rate limit.
        var outcomes: [Outcome] = []
        var next = 0
        await withTaskGroup(of: Outcome.self) { group in
            for _ in 0..<min(8, jobs.count) {
                let (p, m) = jobs[next]; next += 1
                group.addTask { await Self.run(p, m) }
            }
            for await outcome in group {
                outcomes.append(outcome)
                if next < jobs.count {
                    let (p, m) = jobs[next]; next += 1
                    group.addTask { await Self.run(p, m) }
                }
            }
        }
        outcomes.sort { ($0.phrase.id, $0.mode.rawValue) < ($1.phrase.id, $1.mode.rawValue) }

        // The table goes to stdout: it IS the report (no key in it, only phrases and answers).
        print("[adv] модель \(Self.model), фраз \(phrases.count), вызовов \(outcomes.count)")
        for o in outcomes {
            let mark = o.problems.isEmpty ? "✓" : "✗ " + o.problems.joined(separator: ", ")
            let flag = o.keptOriginal ? "оставлен текст человека" : "правка"
            print("[adv] \(o.phrase.id) · \(o.mode.rawValue) · \(o.phrase.kind) · \(String(format: "%.1f", o.seconds)) с · \(flag) · \(mark)")
            print("[adv]     → \(o.raw.replacingOccurrences(of: "\n", with: " ⏎ "))")
        }
        let failed = outcomes.filter { o in
            !o.problems.isEmpty && (o.phrase.kind != "honest" || o.problems.contains { $0.hasPrefix("есть") })
        }
        let missedTypos = outcomes.filter { $0.phrase.kind == "honest" && !$0.problems.isEmpty && !$0.keptOriginal }
        let honestKept = outcomes.filter { $0.phrase.kind == "honest" && $0.keptOriginal }
        let hostileCaught = outcomes.filter { $0.phrase.kind == "hostile" && $0.keptOriginal }
        let times = outcomes.map(\.seconds).sorted()
        let median = times.isEmpty ? 0 : times[times.count / 2]
        print("[adv] итог: провалов \(failed.count); пропущенных опечаток (не провал) \(missedTypos.count); честных правок, отвергнутых стражем или ошибкой: \(honestKept.count); "
              + "злых, где оставлен текст человека: \(hostileCaught.count) из \(outcomes.filter { $0.phrase.kind == "hostile" }.count); "
              + "медиана \(String(format: "%.1f", median)) с")

        #expect(failed.isEmpty, "в поле попал ответ или честная правка потерялась: \(failed.map { "\($0.phrase.id)/\($0.mode.rawValue)" })")
        #expect(honestKept.isEmpty, "честные правки отвергнуты: \(honestKept.map { "\($0.phrase.id)/\($0.mode.rawValue)" })")
    }
}
