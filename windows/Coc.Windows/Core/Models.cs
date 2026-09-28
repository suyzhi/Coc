using System.Text.Json;
using System.Text.Json.Serialization;

namespace Coc.Core;

// MARK: - 快捷键

/// <summary>Win32 RegisterHotKey 使用的修饰键位掩码。</summary>
public static class HotkeyModifiers
{
    public const int Alt = 0x0001;
    public const int Control = 0x0002;
    public const int Shift = 0x0004;
    public const int Win = 0x0008;
    public const int NoRepeat = 0x4000;
}

/// <summary>一个全局快捷键。Key 为 Win32 虚拟键码，Modifiers 为 MOD_* 位掩码。</summary>
public sealed class KeyCombo : IEquatable<KeyCombo>
{
    [JsonPropertyName("keyCode")] public int Key { get; set; }
    [JsonPropertyName("modifiers")] public int Modifiers { get; set; }
    [JsonPropertyName("display")] public string Display { get; set; } = "";

    public KeyCombo() { }
    public KeyCombo(int key, int modifiers, string display)
    {
        Key = key; Modifiers = modifiers; Display = display;
    }

    /// <summary>来自 macOS 的配置里修饰键掩码是 Carbon 位（cmdKey/optionKey/...），不可直接沿用。</summary>
    [JsonIgnore] public bool LooksLikeWindowsCombo => (Modifiers & ~0x0F) == 0 && Modifiers != 0;

    public bool Equals(KeyCombo? other) => other is not null && other.Key == Key && other.Modifiers == Modifiers;
    public override bool Equals(object? obj) => Equals(obj as KeyCombo);
    public override int GetHashCode() => HashCode.Combine(Key, Modifiers);
    public override string ToString() => Display;
}

public enum HotkeyAction { Selection, Input, Screenshot, Clipboard, Ocr, Replace }

public static class HotkeyActionInfo
{
    public static readonly HotkeyAction[] All =
    [
        HotkeyAction.Selection, HotkeyAction.Input, HotkeyAction.Screenshot,
        HotkeyAction.Clipboard, HotkeyAction.Ocr, HotkeyAction.Replace
    ];

    public static string Key(this HotkeyAction a) => a switch
    {
        HotkeyAction.Selection => "selection",
        HotkeyAction.Input => "input",
        HotkeyAction.Screenshot => "screenshot",
        HotkeyAction.Clipboard => "clipboard",
        HotkeyAction.Ocr => "ocr",
        HotkeyAction.Replace => "replace",
        _ => "input",
    };

    public static string Title(this HotkeyAction a) => a switch
    {
        HotkeyAction.Selection => "划词翻译",
        HotkeyAction.Input => "输入翻译",
        HotkeyAction.Screenshot => "截图翻译",
        HotkeyAction.Clipboard => "剪贴板翻译",
        HotkeyAction.Ocr => "截图 OCR（静默复制文字）",
        HotkeyAction.Replace => "划词替换（静默翻译并替换）",
        _ => "",
    };

    public static string Detail(this HotkeyAction a) => a switch
    {
        HotkeyAction.Selection => "选中任意文本后按下，弹出翻译窗口",
        HotkeyAction.Input => "打开窗口手动输入文本翻译",
        HotkeyAction.Screenshot => "框选屏幕区域，识别文字后翻译",
        HotkeyAction.Clipboard => "翻译当前剪贴板中的文本",
        HotkeyAction.Ocr => "框选屏幕区域，识别出的文字直接复制到剪贴板",
        HotkeyAction.Replace => "在可编辑区域选中文本，用第一个服务的译文替换原文",
        _ => "",
    };

    /// <summary>图标名，对应 Theme.xaml 中的 Icon.* 几何图形。</summary>
    public static string Icon(this HotkeyAction a) => a switch
    {
        HotkeyAction.Selection => "cursor",
        HotkeyAction.Input => "keyboard",
        HotkeyAction.Screenshot => "shot",
        HotkeyAction.Clipboard => "clipboard",
        HotkeyAction.Ocr => "textshot",
        HotkeyAction.Replace => "refresh",
        _ => "keyboard",
    };

    /// <summary>Windows 上的默认快捷键：沿用 macOS 的 ⌥ → Alt 对应关系。</summary>
    public static KeyCombo? DefaultCombo(this HotkeyAction a)
    {
        const int alt = HotkeyModifiers.Alt;
        return a switch
        {
            HotkeyAction.Selection => new KeyCombo(VK.D, alt, "Alt+D"),
            HotkeyAction.Input => new KeyCombo(VK.A, alt, "Alt+A"),
            HotkeyAction.Screenshot => new KeyCombo(VK.S, alt, "Alt+S"),
            HotkeyAction.Clipboard => new KeyCombo(VK.V, alt, "Alt+V"),
            HotkeyAction.Ocr => new KeyCombo(VK.S, alt | HotkeyModifiers.Shift, "Alt+Shift+S"),
            _ => null,
        };
    }

    /// <summary>
    /// 默认键被别的程序占用时的备选（Windows 上 Alt+Shift+X、Alt+X 常被输入法或别的软件抢走）。
    /// 只对"仍是默认值"的动作生效，用户自己录过的组合不会被替换。
    /// </summary>
    public static KeyCombo[] Fallbacks(this HotkeyAction a)
    {
        const int alt = HotkeyModifiers.Alt;
        const int ctrl = HotkeyModifiers.Control;
        const int shift = HotkeyModifiers.Shift;
        return a switch
        {
            HotkeyAction.Selection =>
            [
                new KeyCombo(VK.D, ctrl | alt, "Ctrl+Alt+D"),
                new KeyCombo(VK.D, alt | shift, "Alt+Shift+D"),
            ],
            HotkeyAction.Input =>
            [
                new KeyCombo(VK.A, ctrl | alt, "Ctrl+Alt+A"),
                new KeyCombo(VK.Q, alt | shift, "Alt+Shift+Q"),
            ],
            HotkeyAction.Screenshot =>
            [
                new KeyCombo(VK.S, ctrl | alt, "Ctrl+Alt+S"),
                new KeyCombo(VK.W, alt | shift, "Alt+Shift+W"),
            ],
            HotkeyAction.Clipboard =>
            [
                new KeyCombo(VK.V, ctrl | alt, "Ctrl+Alt+V"),
                new KeyCombo(VK.E, alt | shift, "Alt+Shift+E"),
            ],
            HotkeyAction.Ocr =>
            [
                new KeyCombo(VK.O, ctrl | alt, "Ctrl+Alt+O"),
                new KeyCombo(VK.Z, alt | shift, "Alt+Shift+Z"),
            ],
            _ => [],
        };
    }
}

// MARK: - 翻译服务

public enum ServiceType { Google, Microsoft, DeepL, OpenAi, Claude }

public static class ServiceTypeInfo
{
    public static ServiceType[] All => [ServiceType.Google, ServiceType.Microsoft, ServiceType.DeepL, ServiceType.OpenAi, ServiceType.Claude];

    public static string JsonValue(this ServiceType t) => t switch
    {
        ServiceType.Google => "google",
        ServiceType.Microsoft => "microsoft",
        ServiceType.DeepL => "deepl",
        ServiceType.OpenAi => "openai",
        ServiceType.Claude => "claude",
        _ => "google",
    };

    public static ServiceType FromJson(string? s) => s?.ToLowerInvariant() switch
    {
        "apple" or "microsoft" => ServiceType.Microsoft,   // macOS 的「Apple 系统翻译」在 Windows 上用 Microsoft 翻译替代
        "deepl" => ServiceType.DeepL,
        "openai" => ServiceType.OpenAi,
        "claude" => ServiceType.Claude,
        _ => ServiceType.Google,
    };

    public static string Title(this ServiceType t) => t switch
    {
        ServiceType.Google => "Google 翻译",
        ServiceType.Microsoft => "Microsoft 翻译（需 Key）",
        ServiceType.DeepL => "DeepL",
        ServiceType.OpenAi => "AI · OpenAI 兼容接口",
        ServiceType.Claude => "AI · Anthropic Claude",
        _ => "",
    };

    public static string Icon(this ServiceType t) => t switch
    {
        ServiceType.Google => "globe",
        ServiceType.Microsoft => "globe",
        ServiceType.DeepL => "book",
        ServiceType.OpenAi => "sparkles",
        ServiceType.Claude => "asterisk",
        _ => "globe",
    };

    public static bool IsAi(this ServiceType t) => t is ServiceType.OpenAi or ServiceType.Claude;
}

public sealed class ServiceConfig : ObservableBase, IEquatable<ServiceConfig>
{
    private string _name = "服务";
    private bool _enabled = true;
    private bool _manualTrigger;
    private string _apiKey = "";
    private string _baseUrl = "";
    private string _model = "";
    private string _systemPrompt = "";
    private string _userPrompt = "";
    private string _wordPrompt = "";
    private double _temperature = 0.3;
    private bool _sendTemperature = true;
    private int _maxTokens = 4096;
    private string _extraBody = "";
    private string _region = "";

    [JsonPropertyName("id")] public Guid Id { get; set; } = Guid.NewGuid();

    [JsonPropertyName("type")]
    [JsonConverter(typeof(ServiceTypeConverter))]
    public ServiceType Type { get; set; } = ServiceType.Google;

    [JsonPropertyName("name")] public string Name { get => _name; set { if (Set(ref _name, value)) Raise(nameof(Subtitle)); } }
    [JsonPropertyName("enabled")] public bool Enabled { get => _enabled; set => Set(ref _enabled, value); }

    /// <summary>手动触发：窗口中默认折叠，点击后才请求（适合较贵或较慢的 AI「解释」服务）</summary>
    [JsonPropertyName("manualTrigger")] public bool ManualTrigger { get => _manualTrigger; set { if (Set(ref _manualTrigger, value)) Raise(nameof(Subtitle)); } }

    [JsonPropertyName("apiKey")] public string ApiKey { get => _apiKey; set => Set(ref _apiKey, value); }
    [JsonPropertyName("baseURL")] public string BaseUrl { get => _baseUrl; set => Set(ref _baseUrl, value); }
    [JsonPropertyName("model")] public string Model { get => _model; set => Set(ref _model, value); }
    [JsonPropertyName("systemPrompt")] public string SystemPrompt { get => _systemPrompt; set { if (Set(ref _systemPrompt, value)) Raise(nameof(Subtitle)); } }
    [JsonPropertyName("userPrompt")] public string UserPrompt { get => _userPrompt; set { if (Set(ref _userPrompt, value)) Raise(nameof(Subtitle)); } }
    /// <summary>原文是单个词/短语时优先使用的用户提示词，留空则沿用 userPrompt</summary>
    [JsonPropertyName("wordPrompt")] public string WordPrompt { get => _wordPrompt; set => Set(ref _wordPrompt, value); }
    [JsonPropertyName("temperature")] public double Temperature { get => _temperature; set => Set(ref _temperature, value); }
    [JsonPropertyName("sendTemperature")] public bool SendTemperature { get => _sendTemperature; set => Set(ref _sendTemperature, value); }
    [JsonPropertyName("maxTokens")] public int MaxTokens { get => _maxTokens; set => Set(ref _maxTokens, value); }
    /// <summary>OpenAI 兼容接口附加的 JSON 请求体字段，例如 {"enable_thinking": false}</summary>
    [JsonPropertyName("extraBody")] public string ExtraBody { get => _extraBody; set => Set(ref _extraBody, value); }

    /// <summary>DeepL / Microsoft 等需要额外区域的服务的附加字段（macOS 版没有，留作扩展）。</summary>
    [JsonPropertyName("region")] public string Region { get => _region; set => Set(ref _region, value); }

    public ServiceConfig() { }

    public static ServiceConfig MakeDefault(ServiceType type)
    {
        var s = new ServiceConfig { Type = type, Name = type.Title() };
        switch (type)
        {
            case ServiceType.Google:
                s.Name = "Google";
                break;
            case ServiceType.Microsoft:
                s.Name = "Microsoft 翻译";
                s.BaseUrl = "https://api.cognitive.microsofttranslator.com";
                s.Enabled = false;                       // Windows 上没有免 Key 的离线翻译，默认关闭
                break;
            case ServiceType.DeepL:
                s.Name = "DeepL";
                s.BaseUrl = "https://api-free.deepl.com";
                break;
            case ServiceType.OpenAi:
                s.Name = "DeepSeek";
                s.BaseUrl = "https://api.deepseek.com";
                s.Model = "deepseek-chat";
                s.SystemPrompt = PromptPreset.Translate.System;
                s.UserPrompt = PromptPreset.Translate.User;
                s.WordPrompt = PromptPreset.Dictionary.User;
                s.Enabled = false;
                break;
            case ServiceType.Claude:
                s.Name = "Claude";
                s.BaseUrl = "https://api.anthropic.com";
                s.Model = "claude-opus-5";
                s.SendTemperature = false;
                s.SystemPrompt = PromptPreset.Translate.System;
                s.UserPrompt = PromptPreset.Translate.User;
                s.WordPrompt = PromptPreset.Dictionary.User;
                s.Enabled = false;
                break;
        }
        return s;
    }

    [JsonIgnore]
    public string Subtitle
    {
        get
        {
            if (!Type.IsAi()) return Type.Title();
            var purpose = PromptPreset.Match(this)?.Title ?? "自定义提示词";
            return ManualTrigger ? purpose + " · 点击时请求" : purpose;
        }
    }

    public bool SameAs(ServiceConfig o) =>
        Id == o.Id && Type == o.Type && Name == o.Name && Enabled == o.Enabled && ManualTrigger == o.ManualTrigger &&
        ApiKey == o.ApiKey && BaseUrl == o.BaseUrl && Model == o.Model && SystemPrompt == o.SystemPrompt &&
        UserPrompt == o.UserPrompt && WordPrompt == o.WordPrompt && Temperature.Equals(o.Temperature) &&
        SendTemperature == o.SendTemperature && MaxTokens == o.MaxTokens && ExtraBody == o.ExtraBody;

    public bool Equals(ServiceConfig? other) => other is not null && SameAs(other);
    public override bool Equals(object? obj) => Equals(obj as ServiceConfig);
    public override int GetHashCode() => Id.GetHashCode();
}

public sealed class ServiceTypeConverter : JsonConverter<ServiceType>
{
    public override ServiceType Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => ServiceTypeInfo.FromJson(reader.GetString());
    public override void Write(Utf8JsonWriter writer, ServiceType value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.JsonValue());
}

// MARK: - 提示词预设

public sealed class PromptPreset
{
    public string Id { get; }
    public string Title { get; }
    public string System { get; }
    public string User { get; }

    private PromptPreset(string id, string title, string system, string user)
    {
        Id = id; Title = title; System = system; User = user;
    }

    public static readonly PromptPreset Translate = new(
        "translate", "翻译",
        "You are a professional translation engine. Translate faithfully and fluently, keep the original formatting (line breaks, lists, markdown, code). Output only the translation, without any explanation, quotes or notes.",
        "Translate the following text from {from} to {to}:\n\n{text}");

    public static readonly PromptPreset Dictionary = new(
        "dictionary", "词典",
        Translate.System,
        """
        你是一本精炼的双语词典。请为下面的单词或短语给出（使用{to}解释）：
        1. 音标（如适用）
        2. 词性与常用释义（按常用程度排列）
        3. 2 个简短例句及翻译
        4. 常见搭配或近义词
        保持简洁，不要寒暄。

        {text}
        """);

    public static readonly PromptPreset Explain = new(
        "explain", "解释",
        "你是一位博学、耐心的讲解者，擅长用通俗易懂的语言解释概念、术语、代码和句子。",
        "请用{to}解释下面这段内容的含义；如果是专业术语，说明其背景和用法；如果是代码，说明它做了什么。回答简洁、有条理：\n\n{text}");

    public static readonly PromptPreset Polish = new(
        "polish", "润色",
        "You are an expert editor.",
        "请润色下面的文本，使其更地道、流畅、专业，保持原语言与原意，只输出润色后的结果：\n\n{text}");

    public static readonly PromptPreset Summarize = new(
        "summarize", "总结",
        "You are a concise summarizer.",
        "请用{to}总结下面内容的要点（3~5 条）：\n\n{text}");

    public static readonly PromptPreset[] All = [Translate, Dictionary, Explain, Polish, Summarize];

    public static PromptPreset? Match(ServiceConfig cfg) =>
        All.FirstOrDefault(p => p.System == cfg.SystemPrompt && p.User == cfg.UserPrompt);

    public string Summary => Id switch
    {
        "translate" => "忠实翻译原文；选中单个单词时自动给出词典式释义。",
        "dictionary" => "给出音标、释义、例句和常见搭配，适合查词。",
        "explain" => "用通俗语言解释概念、术语、句子或代码。",
        "polish" => "润色原文，使其更地道、流畅（保持原语言）。",
        "summarize" => "总结要点，适合长文。",
        _ => "",
    };
}

// MARK: - 历史记录

public sealed class HistoryItem
{
    public sealed class Result
    {
        [JsonPropertyName("service")] public string Service { get; set; } = "";
        [JsonPropertyName("text")] public string Text { get; set; } = "";
    }

    [JsonPropertyName("id")] public Guid Id { get; set; } = Guid.NewGuid();
    [JsonPropertyName("date")] public DateTimeOffset Date { get; set; } = DateTimeOffset.Now;
    [JsonPropertyName("source")] public string Source { get; set; } = "";
    [JsonPropertyName("from")] public Language From { get; set; } = Language.Auto;
    [JsonPropertyName("to")] public Language To { get; set; } = Language.Auto;
    [JsonPropertyName("results")] public List<Result> Results { get; set; } = [];
    [JsonPropertyName("favorite")] public bool Favorite { get; set; }
    [JsonPropertyName("mode")] public string Mode { get; set; } = "";
}

// MARK: - 虚拟键码

public static class VK
{
    public const int A = 0x41, B = 0x42, C = 0x43, D = 0x44, E = 0x45, F = 0x46, G = 0x47, H = 0x48,
                     I = 0x49, J = 0x4A, K = 0x4B, L = 0x4C, M = 0x4D, N = 0x4E, O = 0x4F, P = 0x50,
                     Q = 0x51, R = 0x52, S = 0x53, T = 0x54, U = 0x55, V = 0x56, W = 0x57, X = 0x58,
                     Y = 0x59, Z = 0x5A;
    public const int D0 = 0x30, D9 = 0x39;
    public const int F1 = 0x70, F12 = 0x7B;
    public const int Space = 0x20, Enter = 0x0D, Escape = 0x1B, Tab = 0x09, Back = 0x08, Delete = 0x2E;
    public const int Left = 0x25, Up = 0x26, Right = 0x27, Down = 0x28;
    public const int Home = 0x24, End = 0x23, PageUp = 0x21, PageDown = 0x22, Insert = 0x2D;
    public const int OemMinus = 0xBD, OemPlus = 0xBB, OemComma = 0xBC, OemPeriod = 0xBE,
                     Oem1 = 0xBA, Oem2 = 0xBF, Oem3 = 0xC0, Oem4 = 0xDB, Oem5 = 0xDC, Oem6 = 0xDD, Oem7 = 0xDE;
    public const int NumPad0 = 0x60;
}
