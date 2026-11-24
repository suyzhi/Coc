import Foundation

public enum ServiceType: String, Codable, CaseIterable, Identifiable, Sendable {
    case google
    case apple
    case deepl
    case openai
    case claude

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .google: return "Google 翻译"
        case .apple: return "Apple 系统翻译（离线）"
        case .deepl: return "DeepL"
        case .openai: return "AI · OpenAI 兼容接口"
        case .claude: return "AI · Anthropic Claude"
        }
    }

    public var symbol: String {
        switch self {
        case .google: return "globe"
        case .apple: return "apple.logo"
        case .deepl: return "character.book.closed.fill"
        case .openai: return "sparkles"
        case .claude: return "asterisk"
        }
    }

    public var isAI: Bool { self == .openai || self == .claude }
}

public struct ServiceConfig: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var type: ServiceType
    public var name: String
    public var enabled = true
    /// 手动触发：窗口中默认折叠，点击后才请求（适合较贵或较慢的 AI“解释”服务）
    public var manualTrigger = false
    public var apiKey = ""
    public var baseURL = ""
    public var model = ""
    public var systemPrompt = ""
    public var userPrompt = ""
    /// 原文是单个词/短语时优先使用的用户提示词，留空则沿用 userPrompt
    public var wordPrompt = ""
    public var temperature = 0.3
    public var sendTemperature = true
    public var maxTokens = 4096
    /// OpenAI 兼容接口附加的 JSON 请求体字段，例如 {"enable_thinking": false}
    public var extraBody = ""

    public init(type: ServiceType, name: String) {
        self.type = type
        self.name = name
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)).flatMap { $0 } ?? d }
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

    public static func makeDefault(_ type: ServiceType) -> ServiceConfig {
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

    // MARK: - 配置变更（纯函数，便于一次性写回与自测）

    /// 去掉名称末尾所有「 · 用途」后缀，得到基础名称。
    public var baseName: String {
        var name = name
        let suffixes = PromptPreset.all.map { " · \($0.title)" }
        while let suffix = suffixes.first(where: { name.hasSuffix($0) }) {
            name.removeLast(suffix.count)
        }
        return name
    }

    public mutating func applyPurpose(_ p: PromptPreset) {
        systemPrompt = p.system
        userPrompt = p.user
        wordPrompt = p.id == "translate" ? PromptPreset.dictionary.user : ""
        manualTrigger = p.id != "translate" && p.id != "dictionary"
        name = p.id == "translate" ? baseName : "\(baseName) · \(p.title)"
    }

    public mutating func applyProvider(_ p: ProviderPreset) {
        let oldName = ProviderPreset.matching(self)?.name
        let suffix = String(name.dropFirst(baseName.count))
        baseURL = p.baseURL
        if !p.model.isEmpty { model = p.model }
        if let oldName, baseName == oldName { name = p.name + suffix }
    }
}
