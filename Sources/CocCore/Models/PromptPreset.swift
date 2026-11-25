import Foundation

/// 提示词预设（翻译 / 词典 / 解释 / 润色 / 总结）。
public struct PromptPreset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let system: String
    public let user: String

    public init(id: String, title: String, system: String, user: String) {
        self.id = id
        self.title = title
        self.system = system
        self.user = user
    }

    public static let translate = PromptPreset(
        id: "translate", title: "翻译",
        system: "You are a professional translation engine. Translate faithfully and fluently, keep the original formatting (line breaks, lists, markdown, code). Output only the translation, without any explanation, quotes or notes.",
        user: "Translate the following text from {from} to {to}:\n\n{text}")

    public static let dictionary = PromptPreset(
        id: "dictionary", title: "词典",
        system: translate.system,
        user: """
        你是一本精炼的双语词典。请为下面的单词或短语给出（使用{to}解释）：
        1. 音标（如适用）
        2. 词性与常用释义（按常用程度排列）
        3. 2 个简短例句及翻译
        4. 常见搭配或近义词
        保持简洁，不要寒暄。

        {text}
        """)

    public static let explain = PromptPreset(
        id: "explain", title: "解释",
        system: "你是一位博学、耐心的讲解者，擅长用通俗易懂的语言解释概念、术语、代码和句子。",
        user: "请用{to}解释下面这段内容的含义；如果是专业术语，说明其背景和用法；如果是代码，说明它做了什么。回答简洁、有条理：\n\n{text}")

    public static let polish = PromptPreset(
        id: "polish", title: "润色",
        system: "You are an expert editor.",
        user: "请润色下面的文本，使其更地道、流畅、专业，保持原语言与原意，只输出润色后的结果：\n\n{text}")

    public static let summarize = PromptPreset(
        id: "summarize", title: "总结",
        system: "You are a concise summarizer.",
        user: "请用{to}总结下面内容的要点（3~5 条）：\n\n{text}")

    public static let all: [PromptPreset] = [translate, dictionary, explain, polish, summarize]

    public static func match(_ cfg: ServiceConfig) -> PromptPreset? {
        all.first { $0.system == cfg.systemPrompt && $0.user == cfg.userPrompt }
    }

    public var summary: String {
        switch id {
        case "translate": return "忠实翻译原文；选中单个单词时自动给出词典式释义。"
        case "dictionary": return "给出音标、释义、例句和常见搭配，适合查词。"
        case "explain": return "用通俗语言解释概念、术语、句子或代码。"
        case "polish": return "润色原文，使其更地道、流畅（保持原语言）。"
        case "summarize": return "总结要点，适合长文。"
        default: return ""
        }
    }
}
