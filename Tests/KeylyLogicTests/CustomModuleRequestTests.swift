import Foundation
import Testing
@testable import KeylyLogic

/// The try-out must send exactly what the real run sends — otherwise it shows the model's
/// answer to the bare sample, not what the module will do.
@Suite("Custom module request")
struct CustomModuleRequestTests {

    @Test("Request carries the instruction and the text")
    func carriesBoth() {
        let r = CustomAIModule.requestText(instruction: "Translate to Greek", text: "Привет")
        #expect(r.contains("Translate to Greek"))
        #expect(r.contains("Привет"))
    }

    @Test("Service wrapper is English, so an English UI doesn't get a mixed-language request")
    func wrapperHasNoCyrillic() {
        let wrapper = CustomAIModule.requestText(instruction: "", text: "")
            + CustomAIModule.systemPrompt
        #expect(!wrapper.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) })
    }
}

/// A module switched off in the UI must stay off after it is saved and loaded again.
@Suite("Custom module persistence")
struct CustomModulePersistenceTests {
    @Test("isEnabled survives encode → decode")
    func disabledStaysDisabled() throws {
        var module = CustomAIModule(name: "Summary", prompt: "Summarize")
        module.isEnabled = false
        let data = try JSONEncoder().encode(module)
        let back = try JSONDecoder().decode(CustomAIModule.self, from: data)
        #expect(back.isEnabled == false)
    }
}

/// An empty instruction is never sent (the model would get a task of nothing, and it is paid for).
/// A new module's instruction used to be the REAL text "Describe what should be done…", which
/// people left in place — such stored modules are read back as empty.
@Suite("Custom module instruction")
struct CustomModuleInstructionTests {
    @Test("Blank or whitespace-only instruction counts as missing")
    func blankIsMissing() {
        #expect(!CustomAIModule(name: "M", prompt: "").hasInstruction)
        #expect(!CustomAIModule(name: "M", prompt: "  \n\t ").hasInstruction)
        #expect(CustomAIModule(name: "M", prompt: "Translate to English").hasInstruction)
    }

    @Test("The former default instruction is read back as empty, in both languages")
    func formerDefaultBecomesEmpty() throws {
        for former in CustomAIModule.formerDefaultPrompts {
            let data = try JSONEncoder().encode(CustomAIModule(name: "M", prompt: former))
            let back = try JSONDecoder().decode(CustomAIModule.self, from: data)
            #expect(back.prompt.isEmpty)
            #expect(!back.hasInstruction)
        }
    }

    @Test("A real instruction survives encode → decode untouched")
    func realInstructionKept() throws {
        let prompt = "Опиши, что нужно сделать с текстом. Потом переведи."
        let data = try JSONEncoder().encode(CustomAIModule(name: "M", prompt: prompt))
        let back = try JSONDecoder().decode(CustomAIModule.self, from: data)
        #expect(back.prompt == prompt)
    }
}
