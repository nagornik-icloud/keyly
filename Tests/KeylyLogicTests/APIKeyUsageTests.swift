import Foundation
import Testing
@testable import KeylyLogic

/// The line under each key in "AI keys": where the key is used, or where it can be picked. Keys are
/// picked on each feature's screen, so this line is the only place the list says what a key does.
@Suite("Where an API key is used")
struct APIKeyUsageTests {

    private let openAIKey = UUID()
    private let claudeKey = UUID()
    private let geminiKey = UUID()
    private let noKey = APIKeySelectionRules.noKeyId
    private let translate = UUID()
    private let summary = UUID()

    private func bindings(errorFix: UUID? = nil, recognition: UUID? = nil, processingOwn: UUID? = nil,
                          custom: [(module: UUID, key: UUID)] = []) -> APIKeyUsage.Bindings {
        APIKeyUsage.Bindings(errorFix: errorFix ?? noKey, recognition: recognition ?? noKey,
                             processingOwn: processingOwn, customModules: custom)
    }

    @Test("Processing following recognition: the key is simply \"Voice\"")
    func sameAsRecognition() {
        let b = bindings(errorFix: openAIKey, recognition: openAIKey)
        #expect(APIKeyUsage.uses(of: openAIKey, in: b) == [.errorFix, .voice(.both)])
    }

    @Test("Processing on its own key: recognition and processing are named apart")
    func ownProcessingKey() {
        // A mixed setup: recognition on OpenAI, typos and processing on Claude.
        let b = bindings(errorFix: claudeKey, recognition: openAIKey, processingOwn: claudeKey)
        #expect(APIKeyUsage.uses(of: openAIKey, in: b) == [.voice(.recognition)])
        #expect(APIKeyUsage.uses(of: claudeKey, in: b) == [.errorFix, .voice(.processing)])
    }

    @Test("Own processing choice on the recognition key itself: still one \"Voice\"")
    func ownChoiceSameKey() {
        let b = bindings(recognition: openAIKey, processingOwn: openAIKey)
        #expect(APIKeyUsage.uses(of: openAIKey, in: b) == [.voice(.both)])
    }

    @Test("No recognition key, processing on Claude: processing only")
    func processingOnly() {
        let b = bindings(processingOwn: claudeKey)
        #expect(APIKeyUsage.uses(of: claudeKey, in: b) == [.voice(.processing)])
    }

    @Test("Custom commands in the window's order, only those on this key")
    func customModulesInOrder() {
        let b = bindings(custom: [(summary, openAIKey), (translate, claudeKey), (UUID(), openAIKey)])
        let uses = APIKeyUsage.uses(of: openAIKey, in: b)
        #expect(uses.count == 2)
        #expect(uses.first == .customModule(summary))
        #expect(!uses.contains(.customModule(translate)))
    }

    @Test("A key nothing uses: an empty line, and the screens to pick it on")
    func unused() {
        let b = bindings(errorFix: claudeKey, recognition: openAIKey)
        #expect(APIKeyUsage.uses(of: geminiKey, in: b).isEmpty)
    }

    @Test("A key that can recognise speech is offered to Voice as a whole")
    func pickPlacesTranscribing() {
        #expect(APIKeyUsage.pickPlaces(canRecognise: true) == [.errorFix, .voice(.both), .customCommands])
    }

    @Test("Claude is offered to voice processing only: recognition would refuse it")
    func pickPlacesClaude() {
        #expect(APIKeyUsage.pickPlaces(canRecognise: false) == [.errorFix, .voice(.processing), .customCommands])
    }

    @Test("Each use leads to the feature whose key it is")
    func useContext() {
        #expect(APIKeyUsage.Use.errorFix.context == .errorFix)
        #expect(APIKeyUsage.Use.voice(.both).context == .voiceToText)
        #expect(APIKeyUsage.Use.voice(.recognition).context == .voiceToText)
        #expect(APIKeyUsage.Use.voice(.processing).context == .textPolish)
        #expect(APIKeyUsage.Use.customModule(translate).context == .customModule(translate))
    }
}
