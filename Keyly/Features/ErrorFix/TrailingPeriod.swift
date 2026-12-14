import Foundation

/// Keeps a typo fix from adding a final period the person never typed.
///
/// The prompt already says so («Если в конце не было точки — не ставь её»), and gpt-4.1-mini obeyed.
/// gpt-6-luna with reasoning off — the default since gpt-4.1-mini shuts down — added the period in
/// 5 of 5 real requests on 13.12.2026, so the rule is held here, not only asked for. A chat message
/// typed without a period stays without one.
enum TrailingPeriod {

    /// Characters that already end the person's text; after them nothing is touched.
    private static let terminators: Set<Character> = [".", "!", "?", "…", ":", ";"]

    /// `output` without the single "." the model appended, when `input` ended with no terminator.
    /// An ellipsis ("...") is the person's or the model's on purpose and stays.
    static func matching(_ output: String, input: String) -> String {
        guard let last = input.trimmingCharacters(in: .whitespacesAndNewlines).last,
              !terminators.contains(last),
              output.hasSuffix("."), !output.hasSuffix("..") else { return output }
        return String(output.dropLast())
    }
}
