import Foundation
import CocCore

public enum PromptRenderer {
    private static func substituteLanguageVariables(_ template: String, _ req: TranslateRequest) -> String {
        let from = req.from == .auto ? req.detected : req.from
        return template
            .replacingOccurrences(of: "{from}", with: from.promptName)
            .replacingOccurrences(of: "{to}", with: req.to.promptName)
            .replacingOccurrences(of: "{from_zh}", with: from.displayName)
            .replacingOccurrences(of: "{to_zh}", with: req.to.displayName)
    }

    public static func render(_ template: String, _ req: TranslateRequest) -> String {
        var out = substituteLanguageVariables(template, req)
        if out.contains("{text}") {
            out = out.replacingOccurrences(of: "{text}", with: req.text)
        } else {
            out += "\n\n" + req.text
        }
        return out
    }

    public static func messages(_ config: ServiceConfig, _ req: TranslateRequest) -> (system: String, user: String) {
        let template: String
        if req.isWord, !config.wordPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            template = config.wordPrompt
        } else if !config.userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            template = config.userPrompt
        } else {
            template = PromptPreset.translate.user
        }
        let system = substituteLanguageVariables(config.systemPrompt, req)
        return (system, render(template, req))
    }
}
