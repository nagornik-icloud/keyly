import Foundation

/// Ready commands a new custom module can start from.
///
/// A new module used to open with an empty instruction and a row of settings: a person who came
/// with "I want a button that makes text politer" had to invent the instruction from nothing.
/// Each template is a ready instruction kept locally in the string catalog — choosing one asks
/// no network and no model, it only fills the module, which stays fully editable.
enum CustomModuleTemplate: String, CaseIterable, Identifiable {
    case translateToEnglish
    case translateToRussian
    case politer
    case shorter
    case simpler
    case formal

    var id: String { rawValue }

    /// Catalog keys: the title becomes the module name, the prompt its instruction.
    var titleKey: String { "modules.custom.template.\(rawValue).title" }
    var promptKey: String { "modules.custom.template.\(rawValue).prompt" }

    var icon: String {
        switch self {
        case .translateToEnglish, .translateToRussian: return "character.bubble"
        case .politer:  return "hand.wave"
        case .shorter:  return "arrow.down.right.and.arrow.up.left"
        case .simpler:  return "text.bubble"
        case .formal:   return "briefcase"
        }
    }

    /// Fills `module` from the template with already-localized `title` and `prompt`.
    ///
    /// The name is replaced only while it is still the placeholder a new module gets (or empty):
    /// a name the person typed is theirs. The source becomes "selected text": a ready command acts
    /// on what is selected, while the module default — the whole field — would send everything
    /// typed there. The shortcut, the key and where the result goes are left as they are.
    func apply(to module: inout CustomAIModule, title: String, prompt: String, placeholderName: String) {
        let currentName = module.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if currentName.isEmpty || currentName == placeholderName {
            module.name = title
        }
        module.prompt = prompt
        module.textSource = .selected
    }
}
