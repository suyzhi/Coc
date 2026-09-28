using Coc.Core;

namespace Coc.Services;

/// <summary>AI 服务商快速填充（对应 macOS 版的 ProviderPreset）。</summary>
public sealed class ProviderPreset
{
    public string Id { get; init; } = "";
    public string Name { get; init; } = "";
    public ServiceType Type { get; init; }
    public string BaseUrl { get; init; } = "";
    public string Model { get; init; } = "";
    public string[] Models { get; init; } = [];

    public static readonly ProviderPreset[] Ai =
    [
        new() { Id = "deepseek", Name = "DeepSeek", Type = ServiceType.OpenAi, BaseUrl = "https://api.deepseek.com", Model = "deepseek-chat",
                Models = ["deepseek-chat", "deepseek-reasoner"] },
        new() { Id = "claude", Name = "Claude", Type = ServiceType.Claude, BaseUrl = "https://api.anthropic.com", Model = "claude-opus-5",
                Models = ["claude-opus-5", "claude-sonnet-5", "claude-haiku-4-5"] },
        new() { Id = "openai", Name = "OpenAI", Type = ServiceType.OpenAi, BaseUrl = "https://api.openai.com/v1", Model = "gpt-4o-mini",
                Models = ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"] },
        new() { Id = "kimi", Name = "Kimi", Type = ServiceType.OpenAi, BaseUrl = "https://api.moonshot.cn/v1", Model = "moonshot-v1-8k" },
        new() { Id = "qwen", Name = "通义千问", Type = ServiceType.OpenAi, BaseUrl = "https://dashscope.aliyuncs.com/compatible-mode/v1", Model = "qwen-plus",
                Models = ["qwen-plus", "qwen-turbo", "qwen-max"] },
        new() { Id = "zhipu", Name = "智谱 GLM", Type = ServiceType.OpenAi, BaseUrl = "https://open.bigmodel.cn/api/paas/v4", Model = "glm-4-flash" },
        new() { Id = "siliconflow", Name = "硅基流动", Type = ServiceType.OpenAi, BaseUrl = "https://api.siliconflow.cn/v1", Model = "deepseek-ai/DeepSeek-V3" },
        new() { Id = "openrouter", Name = "OpenRouter", Type = ServiceType.OpenAi, BaseUrl = "https://openrouter.ai/api/v1", Model = "openai/gpt-4o-mini" },
        new() { Id = "gemini", Name = "Gemini", Type = ServiceType.OpenAi, BaseUrl = "https://generativelanguage.googleapis.com/v1beta/openai", Model = "gemini-2.0-flash" },
        new() { Id = "ollama", Name = "Ollama（本地）", Type = ServiceType.OpenAi, BaseUrl = "http://localhost:11434/v1", Model = "qwen2.5:7b" },
        new() { Id = "lmstudio", Name = "LM Studio（本地）", Type = ServiceType.OpenAi, BaseUrl = "http://localhost:1234/v1", Model = "" },
        new() { Id = "custom", Name = "自定义 OpenAI 兼容接口", Type = ServiceType.OpenAi, BaseUrl = "", Model = "" },
    ];

    public static ProviderPreset? Matching(ServiceConfig cfg)
    {
        var b = cfg.BaseUrl.Trim().TrimEnd('/');
        var hit = Ai.FirstOrDefault(p => p.Type == cfg.Type && p.BaseUrl.Length > 0 && p.BaseUrl == b);
        return hit ?? (cfg.Type == ServiceType.Claude ? Ai.First(p => p.Id == "claude") : null);
    }
}

/// <summary>服务配置的「用途」与「服务商」切换（对应 macOS 版的 applyPurpose / applyProvider）。</summary>
public static class Purpose
{
    /// <summary>去掉名称末尾所有「 · 用途」后缀，得到基础名称。</summary>
    public static string BaseName(this ServiceConfig cfg)
    {
        var name = cfg.Name;
        var suffixes = PromptPreset.All.Select(p => " · " + p.Title).ToArray();
        while (true)
        {
            var hit = suffixes.FirstOrDefault(s => name.EndsWith(s, StringComparison.Ordinal));
            if (hit is null) break;
            name = name[..^hit.Length];
        }
        return name;
    }

    public static void ApplyPurpose(ServiceConfig cfg, PromptPreset p)
    {
        cfg.SystemPrompt = p.System;
        cfg.UserPrompt = p.User;
        cfg.WordPrompt = p.Id == "translate" ? PromptPreset.Dictionary.User : "";
        cfg.ManualTrigger = p.Id != "translate" && p.Id != "dictionary";
        cfg.Name = p.Id == "translate" ? cfg.BaseName() : cfg.BaseName() + " · " + p.Title;
    }

    public static void ApplyProvider(ServiceConfig cfg, ProviderPreset p)
    {
        var oldName = ProviderPreset.Matching(cfg)?.Name;
        var baseName = cfg.BaseName();
        var suffix = cfg.Name.Length > baseName.Length ? cfg.Name[baseName.Length..] : "";
        cfg.BaseUrl = p.BaseUrl;
        if (p.Model.Length > 0) cfg.Model = p.Model;
        if (oldName is not null && baseName == oldName) cfg.Name = p.Name + suffix;
    }
}
