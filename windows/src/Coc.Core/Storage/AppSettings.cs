using System.Text.Json;
using System.Text.Json.Serialization;
using Coc.Core.Languages;
using Coc.Core.Models;

namespace Coc.Core.Storage;

[JsonConverter(typeof(WindowPositionJsonConverter))]
public enum WindowPosition
{
    Mouse,
    Center,
    Last
}

public static class WindowPositionExtensions
{
    public static readonly IReadOnlyList<WindowPosition> All = Enum.GetValues<WindowPosition>();

    public static string ToRawValue(this WindowPosition pos) => pos switch
    {
        WindowPosition.Mouse => "mouse",
        WindowPosition.Center => "center",
        WindowPosition.Last => "last",
        _ => "mouse"
    };

    public static WindowPosition FromRawValue(string? value) => value?.ToLowerInvariant() switch
    {
        "mouse" => WindowPosition.Mouse,
        "center" => WindowPosition.Center,
        "last" => WindowPosition.Last,
        _ => WindowPosition.Mouse
    };

    public static string Title(this WindowPosition pos) => pos switch
    {
        WindowPosition.Mouse => "跟随鼠标",
        WindowPosition.Center => "屏幕中上方",
        WindowPosition.Last => "上次关闭的位置",
        _ => "跟随鼠标"
    };
}

public sealed class WindowPositionJsonConverter : JsonConverter<WindowPosition>
{
    public override WindowPosition Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => WindowPositionExtensions.FromRawValue(reader.GetString());

    public override void Write(Utf8JsonWriter writer, WindowPosition value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.ToRawValue());
}

/// <summary>
/// 所有可持久化的设置。字段均给默认值，旧版本或跨平台配置缺字段时也能正常解码。
/// </summary>
public sealed class SettingsData
{
    [JsonPropertyName("services")]
    public List<ServiceConfig> Services { get; set; } = CreateDefaultServices();

    [JsonPropertyName("hotkeys")]
    public Dictionary<string, KeyCombo> Hotkeys { get; set; } = CreateDefaultHotkeys();

    [JsonPropertyName("primaryLanguage")]
    public Language PrimaryLanguage { get; set; } = Language.ZhHans;

    [JsonPropertyName("secondaryLanguage")]
    public Language SecondaryLanguage { get; set; } = Language.En;

    [JsonPropertyName("windowPosition")]
    public WindowPosition WindowPosition { get; set; } = WindowPosition.Mouse;

    [JsonPropertyName("inputWindowPosition")]
    public WindowPosition InputWindowPosition { get; set; } = WindowPosition.Center;

    [JsonPropertyName("windowWidth")]
    public double WindowWidth { get; set; } = 520;

    [JsonPropertyName("maxWindowHeight")]
    public double MaxWindowHeight { get; set; } = 680;

    [JsonPropertyName("fontSize")]
    public double FontSize { get; set; } = 14;

    [JsonPropertyName("splitCompareMode")]
    public bool SplitCompareMode { get; set; }

    [JsonPropertyName("autoCopyFirstResult")]
    public bool AutoCopyFirstResult { get; set; }

    [JsonPropertyName("closeOnDeactivate")]
    public bool CloseOnDeactivate { get; set; } = true;

    [JsonPropertyName("mergeLineBreaks")]
    public bool MergeLineBreaks { get; set; }

    [JsonPropertyName("splitIdentifiers")]
    public bool SplitIdentifiers { get; set; } = true;

    [JsonPropertyName("trimWhitespace")]
    public bool TrimWhitespace { get; set; } = true;

    [JsonPropertyName("useCopyFallback")]
    public bool UseCopyFallback { get; set; } = true;

    [JsonPropertyName("showSourceWhenSelecting")]
    public bool ShowSourceWhenSelecting { get; set; } = true;

    [JsonPropertyName("keepInputOnReopen")]
    public bool KeepInputOnReopen { get; set; }

    [JsonPropertyName("historyEnabled")]
    public bool HistoryEnabled { get; set; } = true;

    [JsonPropertyName("historyLimit")]
    public int HistoryLimit { get; set; } = 1000;

    [JsonPropertyName("ocrMergeParagraphs")]
    public bool OcrMergeParagraphs { get; set; } = true;

    [JsonPropertyName("ocrLanguages")]
    public List<Language> OcrLanguages { get; set; } = [Language.ZhHans, Language.En, Language.Ja];

    [JsonPropertyName("ocrShowHUD")]
    public bool OcrShowHud { get; set; } = true;

    [JsonPropertyName("statusClickOpensInput")]
    public bool StatusClickOpensInput { get; set; } = true;

    [JsonPropertyName("onboarded")]
    public bool Onboarded { get; set; }

    [JsonPropertyName("lastWindowOrigin")]
    public double[]? LastWindowOrigin { get; set; }

    public static List<ServiceConfig> CreateDefaultServices()
    {
        var deepseek = ServiceConfig.MakeDefault(ServiceType.OpenAI);
        deepseek.Enabled = false;
        return
        [
            ServiceConfig.MakeDefault(ServiceType.Bing),
            ServiceConfig.MakeDefault(ServiceType.Google),
            deepseek
        ];
    }

    public static Dictionary<string, KeyCombo> CreateDefaultHotkeys()
    {
        var dict = new Dictionary<string, KeyCombo>();
        foreach (var action in HotkeyActionExtensions.All)
        {
            var combo = action.DefaultCombo();
            if (combo is not null)
            {
                dict[action.ToRawValue()] = combo;
            }
        }
        return dict;
    }

    /// <summary>修复跨平台导入时可能出现的空集合或 macOS 键码不兼容问题。</summary>
    public void NormalizeAfterLoad()
    {
        Services ??= CreateDefaultServices();
        Hotkeys ??= CreateDefaultHotkeys();
        OcrLanguages ??= [Language.ZhHans, Language.En, Language.Ja];
        if (WindowWidth < 380) WindowWidth = 520;
        if (MaxWindowHeight < 300) MaxWindowHeight = 680;
        if (FontSize < 11 || FontSize > 24) FontSize = 14;
        if (HistoryLimit <= 0) HistoryLimit = 1000;

        // 若导入自 macOS 配置（含 ⌥/⌘ 符号且修饰键为 Carbon 掩码 >= 256），自动映射回 Windows 默认热键
        var hasMacHotkeys = Hotkeys.Values.Any(c =>
            c.Modifiers >= 0x100 || c.Display.Contains('⌥') || c.Display.Contains('⌘'));
        if (hasMacHotkeys)
        {
            Hotkeys = CreateDefaultHotkeys();
        }
    }
}

public sealed class AppSettings
{
    private static readonly Lazy<AppSettings> LazyShared = new(() => new AppSettings());
    public static AppSettings Shared => LazyShared.Value;

    private readonly DebouncedJsonStorage<SettingsData> _storage;
    private SettingsData _data;

    public event Action? Changed;
    public event Action? ServicesChanged;
    public event Action? HotkeysChanged;

    public SettingsData Data
    {
        get => _data;
        set
        {
            _data = value ?? new SettingsData();
            _data.NormalizeAfterLoad();
            ScheduleSave();
            RaiseAllChanged();
        }
    }

    public AppSettings(string? storagePath = null)
    {
        _storage = new DebouncedJsonStorage<SettingsData>(
            storagePath ?? AppPaths.SettingsPath,
            TimeSpan.FromMilliseconds(400),
            DebouncedJsonStorage<SettingsData>.DefaultOptions(indented: true));

        _data = _storage.Load() ?? new SettingsData();
        _data.NormalizeAfterLoad();
    }

    public void NotifyChanged(bool servicesChanged = false, bool hotkeysChanged = false)
    {
        ScheduleSave();
        Changed?.Invoke();
        if (servicesChanged) ServicesChanged?.Invoke();
        if (hotkeysChanged) HotkeysChanged?.Invoke();
    }

    private void RaiseAllChanged()
    {
        Changed?.Invoke();
        ServicesChanged?.Invoke();
        HotkeysChanged?.Invoke();
    }

    private void ScheduleSave() => _storage.ScheduleSave(() => _data);

    public KeyCombo? ComboFor(HotkeyAction action) =>
        _data.Hotkeys.TryGetValue(action.ToRawValue(), out var combo) ? combo : null;

    public IReadOnlyDictionary<HotkeyAction, KeyCombo> HotkeyBindings
    {
        get
        {
            var dict = new Dictionary<HotkeyAction, KeyCombo>();
            foreach (var action in HotkeyActionExtensions.All)
            {
                var combo = ComboFor(action);
                if (combo is not null) dict[action] = combo;
            }
            return dict;
        }
    }

    public void SetCombo(KeyCombo? combo, HotkeyAction action)
    {
        if (combo is null)
            _data.Hotkeys.Remove(action.ToRawValue());
        else
            _data.Hotkeys[action.ToRawValue()] = combo;

        NotifyChanged(hotkeysChanged: true);
    }

    public IReadOnlyList<ServiceConfig> EnabledServices =>
        _data.Services.Where(s => s.Enabled).ToList();

    public void SaveNow() => _storage.SaveNow(_data);

    public void ExportSettings(string targetPath) => _storage.Write(_data, targetPath);

    public void ImportSettings(string sourcePath)
    {
        var loaded = _storage.Read(sourcePath);
        loaded.NormalizeAfterLoad();
        _data = loaded;
        SaveNow();
        RaiseAllChanged();
    }
}
