import Foundation
import Carbon.HIToolbox

// MARK: - 快捷键

struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt32
    /// Carbon 修饰键掩码（cmdKey / optionKey / controlKey / shiftKey）
    var modifiers: UInt32
    var display: String
}

enum HotkeyAction: String, CaseIterable, Codable, Identifiable {
    case selection      // 划词翻译
    case input          // 输入翻译
    case screenshot     // 截图翻译
    case clipboard      // 剪贴板翻译
    case ocr            // 静默截图 OCR（识别后复制）
    case replace        // 划词替换（翻译后直接替换选中文本）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selection: return "划词翻译"
        case .input: return "输入翻译"
        case .screenshot: return "截图翻译"
        case .clipboard: return "剪贴板翻译"
        case .ocr: return "截图 OCR（静默复制文字）"
        case .replace: return "划词替换（静默翻译并替换）"
        }
    }

    var detail: String {
        switch self {
        case .selection: return "选中任意文本后按下，弹出翻译窗口"
        case .input: return "打开窗口手动输入文本翻译"
        case .screenshot: return "框选屏幕区域，识别文字后翻译"
        case .clipboard: return "翻译当前剪贴板中的文本"
        case .ocr: return "框选屏幕区域，识别出的文字直接复制到剪贴板"
        case .replace: return "在可编辑区域选中文本，用第一个服务的译文替换原文"
        }
    }

    var symbol: String {
        switch self {
        case .selection: return "character.cursor.ibeam"
        case .input: return "keyboard"
        case .screenshot: return "viewfinder"
        case .clipboard: return "doc.on.clipboard"
        case .ocr: return "text.viewfinder"
        case .replace: return "arrow.triangle.2.circlepath"
        }
    }

    var defaultCombo: KeyCombo? {
        let opt = UInt32(optionKey)
        switch self {
        case .selection: return KeyCombo(keyCode: UInt32(kVK_ANSI_D), modifiers: opt, display: "⌥D")
        case .input: return KeyCombo(keyCode: UInt32(kVK_ANSI_A), modifiers: opt, display: "⌥A")
        case .screenshot: return KeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: opt, display: "⌥S")
        case .clipboard: return KeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: opt, display: "⌥V")
        case .ocr: return KeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: opt | UInt32(shiftKey), display: "⌥⇧S")
        case .replace: return nil
        }
    }
}

// MARK: - 翻译服务

enum ServiceType: String, Codable, CaseIterable, Identifiable {
    case google
    case apple
    case deepl
    case openai
    case claude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .google: return "Google 翻译"
        case .apple: return "Apple 系统翻译（离线）"
        case .deepl: return "DeepL"
        case .openai: return "AI · OpenAI 兼容接口"
        case .claude: return "AI · Anthropic Claude"
        }
    }

    var symbol: String {
        switch self {
        case .google: return "globe"
        case .apple: return "apple.logo"
        case .deepl: return "character.book.closed.fill"
        case .openai: return "sparkles"
        case .claude: return "asterisk"
        }
    }

    var isAI: Bool { self == .openai || self == .claude }
}

struct ServiceConfig: Codable, Identifiable, Equatable {
    var id = UUID()
    var type: ServiceType
    var name: String
    var enabled = true
    /// 手动触发：窗口中默认折叠，点击后才请求（适合较贵或较慢的 AI“解释”服务）
    var manualTrigger = false
    var apiKey = ""
    var baseURL = ""
    var model = ""
    var systemPrompt = ""
    var userPrompt = ""
    /// 原文是单个词/短语时优先使用的用户提示词，留空则沿用 userPrompt
    var wordPrompt = ""
    var temperature = 0.3
    var sendTemperature = true
    var maxTokens = 4096
    /// OpenAI 兼容接口附加的 JSON 请求体字段，例如 {"enable_thinking": false}
    var extraBody = ""

    init(type: ServiceType, name: String) {
        self.type = type
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) .flatMap { $0 } ?? d }
        id = v(.id, UUID())
        type = v(.type, .google)
        name = v(.name, "服务")
        enabled = v(.enabled, true)
        manualTrigger = v(.manualTrigger, false)
        apiKey = v(.apiKey, "")
        baseURL = v(.baseURL, "")
        model = v(.model, "")
        systemPrompt = v(.systemPrompt, "")
        userPrompt = v(.userPrompt, "")
        wordPrompt = v(.wordPrompt, "")
        temperature = v(.temperature, 0.3)
        sendTemperature = v(.sendTemperature, true)
        maxTokens = v(.maxTokens, 4096)
        extraBody = v(.extraBody, "")
    }

    static func makeDefault(_ type: ServiceType) -> ServiceConfig {
        var s = ServiceConfig(type: type, name: type.title)
        switch type {
        case .google:
            s.name = "Google"
        case .apple:
            s.name = "Apple 翻译"
        case .deepl:
            s.name = "DeepL"
            s.baseURL = "https://api-free.deepl.com"
        case .openai:
            s.name = "DeepSeek"
            s.baseURL = "https://api.deepseek.com"
            s.model = "deepseek-chat"
            s.systemPrompt = PromptPreset.translate.system
            s.userPrompt = PromptPreset.translate.user
            s.wordPrompt = PromptPreset.dictionary.user
        case .claude:
            s.name = "Claude"
            s.baseURL = "https://api.anthropic.com"
            s.model = "claude-opus-5"
            s.sendTemperature = false
            s.systemPrompt = PromptPreset.translate.system
            s.userPrompt = PromptPreset.translate.user
            s.wordPrompt = PromptPreset.dictionary.user
        }
        return s
    }
}

// MARK: - 提示词预设

struct PromptPreset: Identifiable {
    let id: String
    let title: String
    let system: String
    let user: String

    static let translate = PromptPreset(
        id: "translate", title: "翻译",
        system: "You are a professional translation engine. Translate faithfully and fluently, keep the original formatting (line breaks, lists, markdown, code). Output only the translation, without any explanation, quotes or notes.",
        user: "Translate the following text from {from} to {to}:\n\n{text}")

    static let dictionary = PromptPreset(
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

    static let explain = PromptPreset(
        id: "explain", title: "解释",
        system: "你是一位博学、耐心的讲解者，擅长用通俗易懂的语言解释概念、术语、代码和句子。",
        user: "请用{to}解释下面这段内容的含义；如果是专业术语，说明其背景和用法；如果是代码，说明它做了什么。回答简洁、有条理：\n\n{text}")

    static let polish = PromptPreset(
        id: "polish", title: "润色",
        system: "You are an expert editor.",
        user: "请润色下面的文本，使其更地道、流畅、专业，保持原语言与原意，只输出润色后的结果：\n\n{text}")

    static let summarize = PromptPreset(
        id: "summarize", title: "总结",
        system: "You are a concise summarizer.",
        user: "请用{to}总结下面内容的要点（3~5 条）：\n\n{text}")

    static let all: [PromptPreset] = [translate, dictionary, explain, polish, summarize]
}

// MARK: - 历史记录

struct HistoryItem: Codable, Identifiable, Equatable {
    struct Result: Codable, Equatable {
        var service: String
        var text: String
    }

    var id = UUID()
    var date = Date()
    var source: String
    var from: Language
    var to: Language
    var results: [Result]
    var favorite = false
    var mode: String = ""
}
