import Foundation
import Testing
@testable import KeylyLogic

/// "After a separator" promises space, Tab and Enter. Live, only the space fired: Enter and Tab
/// never reached the typed buffer. Now they do (as "\r" and "\t"), and the swallowed separator
/// is given back after the insertion — Enter and Tab as KEYS, so a chat still sends and a form
/// still moves to the next field.
@Suite("Snippets: Enter and Tab as separators")
struct SnippetSeparatorTests {

    private let snippet = Snippet(name: "s", content: "c", triggers: ["адр"], isEnabled: true,
                                  triggerMode: .afterSeparator)

    @Test("Enter и Tab после триггера срабатывают и возвращаются как разделитель")
    func enterAndTabFire() {
        let enter = SnippetSearch.match(typed: "пишу адр\r", justTyped: "\r", in: [snippet])
        #expect(enter?.trigger == "адр")
        #expect(enter?.separator == "\r")
        let tab = SnippetSearch.match(typed: "адр\t", justTyped: "\t", in: [snippet])
        #expect(tab?.trigger == "адр")
        #expect(tab?.separator == "\t")
    }

    @Test("Enter перед триггером — граница слова: триггер в начале новой строки срабатывает")
    func enterStartsAWord() {
        let hit = SnippetSearch.match(typed: "привет\rадр ", justTyped: " ", in: [snippet])
        #expect(hit?.trigger == "адр")
    }

    @Test("Enter и Tab отдаются клавишей, пробел — текстом")
    func replay() {
        #expect(Snippet.TriggerMode.replay(for: "\r") == .returnKey)
        #expect(Snippet.TriggerMode.replay(for: "\n") == .returnKey)
        #expect(Snippet.TriggerMode.replay(for: "\t") == .tabKey)
        #expect(Snippet.TriggerMode.replay(for: " ") == .text(" "))
    }

    @Test("Каждый разделитель из подсказки отдаётся обратно")
    func everySeparatorHasAReplay() {
        for separator in Snippet.TriggerMode.separators {
            switch Snippet.TriggerMode.replay(for: separator) {
            case .text(let text): #expect(text == String(separator))
            case .returnKey:      #expect(separator == "\r" || separator == "\n")
            case .tabKey:         #expect(separator == "\t")
            }
        }
    }
}
