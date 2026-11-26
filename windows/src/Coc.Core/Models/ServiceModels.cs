using System.Text.Json;
using System.Text.Json.Serialization;

namespace Coc.Core.Models;

[JsonConverter(typeof(ServiceTypeJsonConverter))]
public enum ServiceType
{
    Google,
    Bing,
    Apple,
    DeepL,
    OpenAI,
    Claude
}

public static class ServiceTypeExtensions
{
    public static readonly IReadOnlyList<ServiceType> WindowsSupported =
    [
        ServiceType.Google,
        ServiceType.Bing,
        ServiceType.DeepL,
        ServiceType.OpenAI,
        ServiceType.Claude
    ];

    public static string ToRawValue(this ServiceType type) => type switch
    {
        ServiceType.Google => "google",
        ServiceType.Bing => "bing",
        ServiceType.Apple => "apple",
        ServiceType.DeepL => "deepl",
        ServiceType.OpenAI => "openai",
        ServiceType.Claude => "claude",
        _ => "google"
    };

    public static ServiceType FromRawValue(string? value) => value?.ToLowerInvariant() switch
    {
        "google" => ServiceType.Google,
        "bing" => ServiceType.Bing,
        "apple" => ServiceType.Apple,
        "deepl" => ServiceType.DeepL,
        "openai" => ServiceType.OpenAI,
        "claude" => ServiceType.Claude,
        _ => ServiceType.Google
    };

    public static string Title(this ServiceType type) => type switch
    {
        ServiceType.Google => "Google 翻译",
        ServiceType.Bing => "Microsoft / Bing 翻译",
        ServiceType.Apple => "Apple 系统翻译（仅 macOS）",
        ServiceType.DeepL => "DeepL",
        ServiceType.OpenAI => "AI · OpenAI 兼容接口",
        ServiceType.Claude => "AI · Anthropic Claude",
        _ => "翻译服务"
    };

    public static bool IsAI(this ServiceType type) => type is ServiceType.OpenAI or ServiceType.Claude;
}

public sealed class ServiceTypeJsonConverter : JsonConverter<ServiceType>
{
    public override ServiceType Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => ServiceTypeExtensions.FromRawValue(reader.GetString());

    public override void Write(Utf8JsonWriter writer, ServiceType value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.ToRawValue());
}

public sealed class ServiceConfig : IEquatable<ServiceConfig>
{
    [JsonPropertyName("id")]
    public Guid Id { get; set; } = Guid.NewGuid();

    [JsonPropertyName("type")]
    public ServiceType Type { get; set; } = ServiceType.Google;

    [JsonPropertyName("name")]
    public string Name { get; set; } = "服务";

    [JsonPropertyName("enabled")]
    public bool Enabled { get; set; } = true;

    /// <summary>手动触发：窗口中默认折叠，点击后才请求（适合较贵或较慢的 AI 解释服务）。</summary>
    [JsonPropertyName("manualTrigger")]
    public bool ManualTrigger { get; set; }

    [JsonPropertyName("apiKey")]
    public string ApiKey { get; set; } = "";

    [JsonPropertyName("baseURL")]
    public string BaseUrl { get; set; } = "";

    [JsonPropertyName("model")]
    public string Model { get; set; } = "";

    [JsonPropertyName("systemPrompt")]
    public string SystemPrompt { get; set; } = "";

    [JsonPropertyName("userPrompt")]
    public string UserPrompt { get; set; } = "";

    /// <summary>原文是单个词/短语时优先使用的用户提示词，留空则沿用 UserPrompt。</summary>
    [JsonPropertyName("wordPrompt")]
    public string WordPrompt { get; set; } = "";

    [JsonPropertyName("temperature")]
    public double Temperature { get; set; } = 0.3;

    [JsonPropertyName("sendTemperature")]
    public bool SendTemperature { get; set; } = true;

    [JsonPropertyName("maxTokens")]
    public int MaxTokens { get; set; } = 4096;

    /// <summary>OpenAI/Claude 兼容接口附加的 JSON 请求体字段，例如 {"enable_thinking": false}。</summary>
    [JsonPropertyName("extraBody")]
    public string ExtraBody { get; set; } = "";

    public ServiceConfig() { }

    public ServiceConfig(ServiceType type, string name)
    {
        Type = type;
        Name = name;
    }

    public static ServiceConfig MakeDefault(ServiceType type)
    {
        var s = new ServiceConfig(type, type.Title());
        switch (type)
        {
            case ServiceType.Google:
                s.Name = "Google";
                break;
            case ServiceType.Bing:
                s.Name = "Bing 翻译";
                break;
            case ServiceType.Apple:
                s.Name = "Apple 翻译";
                s.Enabled = false;
                break;
            case ServiceType.DeepL:
                s.Name = "DeepL";
                s.BaseUrl = "https://api-free.deepl.com";
                break;
            case ServiceType.OpenAI:
                s.Name = "DeepSeek";
                s.BaseUrl = "https://api.deepseek.com";
                s.Model = "deepseek-chat";
                s.SystemPrompt = PromptPreset.Translate.System;
                s.UserPrompt = PromptPreset.Translate.User;
                s.WordPrompt = PromptPreset.Dictionary.User;
                break;
            case ServiceType.Claude:
                s.Name = "Claude";
                s.BaseUrl = "https://api.anthropic.com";
                s.Model = "claude-opus-5";
                s.SendTemperature = false;
                s.SystemPrompt = PromptPreset.Translate.System;
                s.UserPrompt = PromptPreset.Translate.User;
                s.WordPrompt = PromptPreset.Dictionary.User;
                break;
        }
        return s;
    }

    /// <summary>去掉名称末尾所有「 · 用途」后缀，得到基础名称。</summary>
    [JsonIgnore]
    public string BaseName
    {
        get
        {
            var result = Name;
            var suffixes = PromptPreset.All.Select(p => $" · {p.Title}").ToArray();
            while (true)
            {
                var suffix = suffixes.FirstOrDefault(s => result.EndsWith(s, StringComparison.Ordinal));
                if (suffix is null) break;
                result = result[..^suffix.Length];
            }
            return result;
        }
    }

    public void ApplyPurpose(PromptPreset p)
    {
        var baseName = BaseName;
        SystemPrompt = p.System;
        UserPrompt = p.User;
        WordPrompt = p.Id == "translate" ? PromptPreset.Dictionary.User : "";
        ManualTrigger = p.Id is not ("translate" or "dictionary");
        Name = p.Id == "translate" ? baseName : $"{baseName} · {p.Title}";
    }

    public void ApplyProvider(ProviderPreset p)
    {
        var oldName = ProviderPreset.Matching(this)?.Name;
        var baseName = BaseName;
        var suffix = Name[baseName.Length..];
        BaseUrl = p.BaseUrl;
        if (!string.IsNullOrEmpty(p.Model)) Model = p.Model;
        if (oldName is not null && baseName == oldName) Name = p.Name + suffix;
    }

    public ServiceConfig Clone(bool newId = false) => new()
    {
        Id = newId ? Guid.NewGuid() : Id,
        Type = Type,
        Name = Name,
        Enabled = Enabled,
        ManualTrigger = ManualTrigger,
        ApiKey = ApiKey,
        BaseUrl = BaseUrl,
        Model = Model,
        SystemPrompt = SystemPrompt,
        UserPrompt = UserPrompt,
        WordPrompt = WordPrompt,
        Temperature = Temperature,
        SendTemperature = SendTemperature,
        MaxTokens = MaxTokens,
        ExtraBody = ExtraBody
    };

    public bool Equals(ServiceConfig? other)
    {
        if (other is null) return false;
        if (ReferenceEquals(this, other)) return true;
        return Id == other.Id
            && Type == other.Type
            && Name == other.Name
            && Enabled == other.Enabled
            && ManualTrigger == other.ManualTrigger
            && ApiKey == other.ApiKey
            && BaseUrl == other.BaseUrl
            && Model == other.Model
            && SystemPrompt == other.SystemPrompt
            && UserPrompt == other.UserPrompt
            && WordPrompt == other.WordPrompt
            && Math.Abs(Temperature - other.Temperature) < 1e-9
            && SendTemperature == other.SendTemperature
            && MaxTokens == other.MaxTokens
            && ExtraBody == other.ExtraBody;
    }

    public override bool Equals(object? obj) => Equals(obj as ServiceConfig);
    public override int GetHashCode() => Id.GetHashCode();
}
