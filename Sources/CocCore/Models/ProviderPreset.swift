import Foundation

/// AI 服务商预设（Grok / DeepSeek / Claude / OpenAI / Kimi / 通义 / 本地模型等）。
public struct ProviderPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let type: ServiceType
    public let baseURL: String
    public let model: String
    public var models: [String]

    public init(id: String, name: String, type: ServiceType, baseURL: String, model: String, models: [String] = []) {
        self.id = id
        self.name = name
        self.type = type
        self.baseURL = baseURL
        self.model = model
        self.models = models
    }

    public static let ai: [ProviderPreset] = [
        .init(id: "grok", name: "Grok (xAI)", type: .openai, baseURL: "https://api.x.ai/v1", model: "grok-4.20-0309-non-reasoning",
              models: ["grok-4.20-0309-non-reasoning", "grok-4.20-reasoning", "grok-4.7"]),
        .init(id: "deepseek", name: "DeepSeek", type: .openai, baseURL: "https://api.deepseek.com", model: "deepseek-chat",
              models: ["deepseek-chat", "deepseek-reasoner"]),
        .init(id: "claude", name: "Claude", type: .claude, baseURL: "https://api.anthropic.com", model: "claude-opus-5",
              models: ["claude-opus-5", "claude-sonnet-5", "claude-haiku-4-5"]),
        .init(id: "openai", name: "OpenAI", type: .openai, baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini",
              models: ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"]),
        .init(id: "kimi", name: "Kimi", type: .openai, baseURL: "https://api.moonshot.cn/v1", model: "moonshot-v1-8k"),
        .init(id: "qwen", name: "通义千问", type: .openai, baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "qwen-plus",
              models: ["qwen-plus", "qwen-turbo", "qwen-max"]),
        .init(id: "zhipu", name: "智谱 GLM", type: .openai, baseURL: "https://open.bigmodel.cn/api/paas/v4", model: "glm-4-flash"),
        .init(id: "siliconflow", name: "硅基流动", type: .openai, baseURL: "https://api.siliconflow.cn/v1", model: "deepseek-ai/DeepSeek-V3"),
        .init(id: "openrouter", name: "OpenRouter", type: .openai, baseURL: "https://openrouter.ai/api/v1", model: "openai/gpt-4o-mini"),
        .init(id: "gemini", name: "Gemini", type: .openai, baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", model: "gemini-2.0-flash"),
        .init(id: "ollama", name: "Ollama（本地）", type: .openai, baseURL: "http://localhost:11434/v1", model: "qwen2.5:7b"),
        .init(id: "lmstudio", name: "LM Studio（本地）", type: .openai, baseURL: "http://localhost:1234/v1", model: ""),
        .init(id: "custom", name: "自定义 OpenAI 兼容接口", type: .openai, baseURL: "", model: ""),
    ]

    public static func matching(_ cfg: ServiceConfig) -> ProviderPreset? {
        let base = cfg.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return ai.first { $0.type == cfg.type && !$0.baseURL.isEmpty && $0.baseURL == base }
            ?? (cfg.type == .claude ? ai.first { $0.id == "claude" } : nil)
    }
}
