import Foundation
import Testing
@testable import KeylyLogic

/// Ready commands for a new custom module: they fill the module without the network and
/// never take what the person already set.
struct CustomModuleTemplateTests {

    private let placeholder = "Новый модуль"

    @Test("Образец заполняет инструкцию и имя нового модуля, источник — выделенный текст")
    func fillsNewModule() {
        var module = CustomAIModule(name: placeholder, prompt: "")
        CustomModuleTemplate.politer.apply(to: &module, title: "Вежливее", prompt: "Переписать вежливее.",
                                           placeholderName: placeholder)
        #expect(module.name == "Вежливее")
        #expect(module.prompt == "Переписать вежливее.")
        #expect(module.textSource == .selected)
        #expect(module.hasInstruction)
    }

    @Test("Имя, которое человек уже вписал, образец не трогает")
    func keepsOwnName() {
        var module = CustomAIModule(name: "Для клиентов", prompt: "")
        CustomModuleTemplate.formal.apply(to: &module, title: "Деловой тон", prompt: "Деловым тоном.",
                                          placeholderName: placeholder)
        #expect(module.name == "Для клиентов")
        #expect(module.prompt == "Деловым тоном.")
    }

    @Test("Пустое имя заменяется названием образца")
    func emptyNameGetsTitle() {
        var module = CustomAIModule(name: "  ", prompt: "")
        CustomModuleTemplate.shorter.apply(to: &module, title: "Короче", prompt: "Сократить.",
                                           placeholderName: placeholder)
        #expect(module.name == "Короче")
    }

    @Test("Сочетание, включённость и вывод результата остаются как были")
    func keepsOtherSettings() {
        let combo = KeyCombo(keyCode: 0x12, modifiers: [.command, .option])
        var module = CustomAIModule(name: placeholder, prompt: "", hotKey: combo, output: .panel, isEnabled: false)
        CustomModuleTemplate.translateToEnglish.apply(to: &module, title: "t", prompt: "p",
                                                      placeholderName: placeholder)
        #expect(module.hotKey == combo)
        #expect(module.output == .panel)
        #expect(module.isEnabled == false)
    }

    @Test("У каждого образца свои ключи, и они есть в каталоге на обоих языках")
    func everyTemplateIsInCatalog() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Keyly/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = try #require(json?["strings"] as? [String: Any])

        let keys = CustomModuleTemplate.allCases.flatMap { [$0.titleKey, $0.promptKey] }
        #expect(Set(keys).count == keys.count, "ключи образцов повторяются")
        for key in keys {
            let entry = strings[key] as? [String: Any]
            let localizations = entry?["localizations"] as? [String: Any]
            for language in ["ru", "en"] {
                let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
                let value = unit?["value"] as? String ?? ""
                #expect(!value.isEmpty, "«\(key)» без перевода на \(language)")
            }
        }
    }
}
