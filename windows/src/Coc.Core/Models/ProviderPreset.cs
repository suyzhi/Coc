namespace Coc.Core.Models;

/// <summary>AI 服务商预设（Grok / DeepSeek / Claude / OpenAI / Kimi / 通义 / 本地模型等）。</summary>
public sealed record ProviderPreset(
    string Id,
    string Name,
    ServiceType Type,
    string BaseUrl,
    string Model,
    IReadOnlyList<string> Models)
{
    public static readonly IReadOnlyList<ProviderPreset> AI =
    [
        new("grok", "Grok (xAI)", ServiceType.OpenAI, "https://api.x.ai/v1", "grok-4.20-0309-non-reasoning",
            ["grok-4.20-0309-non-reasoning", "grok-4.20-reasoning", "grok-4.7"]),
        new("deepseek", "DeepSeek", ServiceType.OpenAI, "https://api.deepseek.com", "deepseek-chat",
            ["deepseek-chat", "deepseek-reasoner"]),
        new("claude", "Claude", ServiceType.Claude, "https://api.anthropic.com", "claude-opus-5",
            ["claude-opus-5", "claude-sonnet-5", "claude-haiku-4-5"]),
        new("openai", "OpenAI", ServiceType.OpenAI, "https://api.openai.com/v1", "gpt-4o-mini",
            ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"]),
        new("kimi", "Kimi", ServiceType.OpenAI, "https://api.moonshot.cn/v1", "moonshot-v1-8k", []),
        new("qwen", "通义千问", ServiceType.OpenAI, "https://dashscope.aliyuncs.com/compatible-mode/v1", "qwen-plus",
            ["qwen-plus", "qwen-turbo", "qwen-max"]),
        new("zhipu", "智谱 GLM", ServiceType.OpenAI, "https://open.bigmodel.cn/api/paas/v4", "glm-4-flash", []),
        new("siliconflow", "硅基流动", ServiceType.OpenAI, "https://api.siliconflow.cn/v1", "deepseek-ai/DeepSeek-V3", []),
        new("openrouter", "OpenRouter", ServiceType.OpenAI, "https://openrouter.ai/api/v1", "openai/gpt-4o-mini", []),
        new("gemini", "Gemini", ServiceType.OpenAI, "https://generativelanguage.googleapis.com/v1beta/openai", "gemini-2.0-flash", []),
        new("ollama", "Ollama（本地）", ServiceType.OpenAI, "http://localhost:11434/v1", "qwen2.5:7b", []),
        new("lmstudio", "LM Studio（本地）", ServiceType.OpenAI, "http://localhost:1234/v1", "", []),
        new("custom", "自定义 OpenAI 兼容接口", ServiceType.OpenAI, "", "", []),
    ];

    public static ProviderPreset? Matching(ServiceConfig cfg)
    {
        var baseUrl = cfg.BaseUrl.Trim().TrimEnd('/');
        return AI.FirstOrDefault(p => p.Type == cfg.Type && !string.IsNullOrEmpty(p.BaseUrl) && p.BaseUrl == baseUrl)
            ?? (cfg.Type == ServiceType.Claude ? AI.FirstOrDefault(p => p.Id == "claude") : null);
    }
}
