using System.ComponentModel;
using System.IO;
using System.Runtime.CompilerServices;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Coc.Core;

public enum WindowPosition { Mouse, Center, Last }

public static class WindowPositionInfo
{
    public static readonly WindowPosition[] All = [WindowPosition.Mouse, WindowPosition.Center, WindowPosition.Last];
    public static string Title(this WindowPosition p) => p switch
    {
        WindowPosition.Mouse => "跟随鼠标",
        WindowPosition.Center => "屏幕中上方",
        WindowPosition.Last => "上次关闭的位置",
        _ => "",
    };
    public static string JsonValue(this WindowPosition p) => p switch
    {
        WindowPosition.Mouse => "mouse",
        WindowPosition.Center => "center",
        WindowPosition.Last => "last",
        _ => "mouse",
    };
    public static WindowPosition FromJson(string? s) => s switch
    {
        "center" => WindowPosition.Center,
        "last" => WindowPosition.Last,
        _ => WindowPosition.Mouse,
    };
}

public sealed class WindowPositionConverter : JsonConverter<WindowPosition>
{
    public override WindowPosition Read(ref Utf8JsonReader reader, Type t, JsonSerializerOptions o) => WindowPositionInfo.FromJson(reader.GetString());
    public override void Write(Utf8JsonWriter writer, WindowPosition value, JsonSerializerOptions options) => writer.WriteStringValue(value.JsonValue());
}

public static class AppPaths
{
    public static string SupportDir { get; } = Ensure();

    private static string Ensure()
    {
        var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Coc");
        Directory.CreateDirectory(dir);
        return dir;
    }

    public static string Settings => Path.Combine(SupportDir, "settings.json");
    public static string History => Path.Combine(SupportDir, "history.json");
    public static string Log => Path.Combine(SupportDir, "coc.log");
}

/// <summary>所有可持久化的设置。字段均给默认值，旧版本配置缺字段时也能正常解码。</summary>
public sealed class SettingsData : ObservableBase
{
    private List<ServiceConfig> _services = Defaults();
    private Dictionary<string, KeyCombo> _hotkeys = DefaultHotkeys();
    private Language _primaryLanguage = Language.ZhHans;
    private Language _secondaryLanguage = Language.En;
    private WindowPosition _windowPosition = WindowPosition.Mouse;
    private WindowPosition _inputWindowPosition = WindowPosition.Center;
    private double _windowWidth = 460;
    private double _maxWindowHeight = 680;
    private double _fontSize = 14;
    private bool _autoCopyFirstResult;
    private bool _closeOnDeactivate = true;
    private bool _mergeLineBreaks;
    private bool _splitIdentifiers = true;
    private bool _trimWhitespace = true;
    private bool _useCopyFallback = true;
    private bool _showSourceWhenSelecting = true;
    private bool _keepInputOnReopen;
    private bool _historyEnabled = true;
    private int _historyLimit = 1000;
    private bool _ocrMergeParagraphs = true;
    private List<Language> _ocrLanguages = [Language.ZhHans, Language.En, Language.Ja];
    private bool _ocrShowHud = true;
    private bool _statusClickOpensInput = true;
    private bool _onboarded;
    private List<double>? _lastWindowOrigin;

    public static List<ServiceConfig> Defaults() =>
    [
        ServiceConfig.MakeDefault(ServiceType.Google),
        ServiceConfig.MakeDefault(ServiceType.Microsoft),
        ServiceConfig.MakeDefault(ServiceType.OpenAi),
    ];

    public static Dictionary<string, KeyCombo> DefaultHotkeys()
    {
        var d = new Dictionary<string, KeyCombo>();
        foreach (var a in HotkeyActionInfo.All)
        {
            var c = a.DefaultCombo();
            if (c is not null) d[a.Key()] = c;
        }
        return d;
    }

    [JsonPropertyName("services")] public List<ServiceConfig> Services { get => _services; set => Set(ref _services, value); }

    [JsonPropertyName("hotkeys")] public Dictionary<string, KeyCombo> Hotkeys { get => _hotkeys; set => Set(ref _hotkeys, value); }

    [JsonPropertyName("primaryLanguage")]
    [JsonConverter(typeof(LanguageConverter))]
    public Language PrimaryLanguage { get => _primaryLanguage; set => Set(ref _primaryLanguage, value); }

    [JsonPropertyName("secondaryLanguage")]
    [JsonConverter(typeof(LanguageConverter))]
    public Language SecondaryLanguage { get => _secondaryLanguage; set => Set(ref _secondaryLanguage, value); }

    [JsonPropertyName("windowPosition")]
    [JsonConverter(typeof(WindowPositionConverter))]
    public WindowPosition WindowPosition { get => _windowPosition; set => Set(ref _windowPosition, value); }

    [JsonPropertyName("inputWindowPosition")]
    [JsonConverter(typeof(WindowPositionConverter))]
    public WindowPosition InputWindowPosition { get => _inputWindowPosition; set => Set(ref _inputWindowPosition, value); }

    [JsonPropertyName("windowWidth")] public double WindowWidth { get => _windowWidth; set => Set(ref _windowWidth, value); }
    [JsonPropertyName("maxWindowHeight")] public double MaxWindowHeight { get => _maxWindowHeight; set => Set(ref _maxWindowHeight, value); }
    [JsonPropertyName("fontSize")] public double FontSize { get => _fontSize; set => Set(ref _fontSize, value); }
    [JsonPropertyName("autoCopyFirstResult")] public bool AutoCopyFirstResult { get => _autoCopyFirstResult; set => Set(ref _autoCopyFirstResult, value); }
    [JsonPropertyName("closeOnDeactivate")] public bool CloseOnDeactivate { get => _closeOnDeactivate; set => Set(ref _closeOnDeactivate, value); }
    [JsonPropertyName("mergeLineBreaks")] public bool MergeLineBreaks { get => _mergeLineBreaks; set => Set(ref _mergeLineBreaks, value); }
    [JsonPropertyName("splitIdentifiers")] public bool SplitIdentifiers { get => _splitIdentifiers; set => Set(ref _splitIdentifiers, value); }
    [JsonPropertyName("trimWhitespace")] public bool TrimWhitespace { get => _trimWhitespace; set => Set(ref _trimWhitespace, value); }
    [JsonPropertyName("useCopyFallback")] public bool UseCopyFallback { get => _useCopyFallback; set => Set(ref _useCopyFallback, value); }
    [JsonPropertyName("showSourceWhenSelecting")] public bool ShowSourceWhenSelecting { get => _showSourceWhenSelecting; set => Set(ref _showSourceWhenSelecting, value); }
    [JsonPropertyName("keepInputOnReopen")] public bool KeepInputOnReopen { get => _keepInputOnReopen; set => Set(ref _keepInputOnReopen, value); }
    [JsonPropertyName("historyEnabled")] public bool HistoryEnabled { get => _historyEnabled; set => Set(ref _historyEnabled, value); }
    [JsonPropertyName("historyLimit")] public int HistoryLimit { get => _historyLimit; set => Set(ref _historyLimit, value); }
    [JsonPropertyName("ocrMergeParagraphs")] public bool OcrMergeParagraphs { get => _ocrMergeParagraphs; set => Set(ref _ocrMergeParagraphs, value); }

    [JsonPropertyName("ocrLanguages")] public List<Language> OcrLanguages { get => _ocrLanguages; set => Set(ref _ocrLanguages, value); }

    [JsonPropertyName("ocrShowHUD")] public bool OcrShowHud { get => _ocrShowHud; set => Set(ref _ocrShowHud, value); }
    [JsonPropertyName("statusClickOpensInput")] public bool StatusClickOpensInput { get => _statusClickOpensInput; set => Set(ref _statusClickOpensInput, value); }
    [JsonPropertyName("onboarded")] public bool Onboarded { get => _onboarded; set => Set(ref _onboarded, value); }
    [JsonPropertyName("lastWindowOrigin")] public List<double>? LastWindowOrigin { get => _lastWindowOrigin; set => Set(ref _lastWindowOrigin, value); }

    /// <summary>列表内容原地修改后通知界面刷新。</summary>
    public void TouchServices() => Raise(nameof(Services));

    /// <summary>服务列表增删后调用：重新挂上变更订阅并通知界面。</summary>
    public void ServicesChanged()
    {
        AppSettings.Shared.RebindServices();
        Raise(nameof(Services));
    }

    public void TouchHotkeys() => Raise(nameof(Hotkeys));

    public void TouchOcrLanguages() => Raise(nameof(OcrLanguages));

    /// <summary>把 macOS 版 settings.json 里的 Carbon 快捷键丢掉，换成 Windows 默认键。</summary>
    public void NormalizeHotkeys()
    {
        var fixedMap = new Dictionary<string, KeyCombo>();
        foreach (var a in HotkeyActionInfo.All)
        {
            if (Hotkeys.TryGetValue(a.Key(), out var c) && c is not null && c.LooksLikeWindowsCombo) fixedMap[a.Key()] = c;
            else { var d = a.DefaultCombo(); if (d is not null) fixedMap[a.Key()] = d; }
        }
        Hotkeys = fixedMap;
    }
}

public sealed class AppSettings
{
    public static AppSettings Shared { get; } = new();

    public SettingsData Data { get; private set; } = new();

    public event Action? Changed;

    private System.Timers.Timer? _saveTimer;

    private AppSettings() { }

    public void Load()
    {
        try
        {
            if (File.Exists(AppPaths.Settings))
            {
                var json = File.ReadAllText(AppPaths.Settings);
                var loaded = JsonSerializer.Deserialize<SettingsData>(json, Json.Options);
                if (loaded is not null)
                {
                    loaded.NormalizeHotkeys();
                    Hook(loaded);
                    Data = loaded;
                    return;
                }
            }
        }
        catch (Exception ex) { Log.Warn("读取设置失败：" + ex.Message); }

        Data = new SettingsData();
        Hook(Data);
        SaveNow();
    }

    /// <summary>订阅设置本身以及每个服务的属性变化，任一改动都会防抖保存。</summary>
    private void Hook(SettingsData data)
    {
        data.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(SettingsData.Services)) HookServices(data);
            ScheduleSave();
        };
        HookServices(data);
    }

    /// <summary>供设置界面在增删服务后重新挂订阅。</summary>
    public void RebindServices() => HookServices(Data);

    private void HookServices(SettingsData data)
    {
        foreach (var svc in data.Services)
        {
            svc.PropertyChanged -= OnServiceChanged;
            svc.PropertyChanged += OnServiceChanged;
        }
    }

    private void OnServiceChanged(object? sender, System.ComponentModel.PropertyChangedEventArgs e) => ScheduleSave();

    public void SaveNow()
    {
        try
        {
            File.WriteAllText(AppPaths.Settings, JsonSerializer.Serialize(Data, Json.PrettyOptions));
        }
        catch (Exception ex) { Log.Warn("保存设置失败：" + ex.Message); }
    }

    private void ScheduleSave()
    {
        _saveTimer?.Stop();
        _saveTimer?.Dispose();
        _saveTimer = new System.Timers.Timer(400) { AutoReset = false };
        _saveTimer.Elapsed += (_, _) => SaveNow();
        _saveTimer.Start();
        Changed?.Invoke();
    }

    public KeyCombo? Combo(HotkeyAction a) => Data.Hotkeys.TryGetValue(a.Key(), out var c) ? c : null;

    public void SetCombo(KeyCombo? combo, HotkeyAction a)
    {
        var map = new Dictionary<string, KeyCombo>(Data.Hotkeys);
        if (combo is null) map.Remove(a.Key()); else map[a.Key()] = combo;
        Data.Hotkeys = map;
    }

    public List<ServiceConfig> EnabledServices => Data.Services.Where(s => s.Enabled).ToList();

    public void ExportTo(string path) => File.WriteAllText(path, JsonSerializer.Serialize(Data, Json.PrettyOptions));

    public void ImportFrom(string path)
    {
        var loaded = JsonSerializer.Deserialize<SettingsData>(File.ReadAllText(path), Json.Options)
                     ?? throw new InvalidOperationException("配置文件无法解析");
        loaded.NormalizeHotkeys();
        Hook(loaded);
        Data = loaded;
        SaveNow();
        Changed?.Invoke();
    }
}

public static class Json
{
    public static readonly JsonSerializerOptions Options = new()
    {
        PropertyNameCaseInsensitive = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true,
        NumberHandling = JsonNumberHandling.AllowReadingFromString,
    };

    public static readonly JsonSerializerOptions PrettyOptions = new(Options) { WriteIndented = true };
}

/// <summary>极小的 INotifyPropertyChanged 基类，供设置与历史绑定使用。</summary>
public abstract class ObservableBase : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;

    /// <summary>赋值并在变化时通知；返回是否真的发生了变化。</summary>
    protected bool Set<T>(ref T field, T value, [CallerMemberName] string? name = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return false;
        field = value;
        Raise(name);
        return true;
    }

    protected void Raise(string? name) => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name ?? ""));
}

public static class Log
{
    private static readonly object Gate = new();

    public static void Write(string message)
    {
        try
        {
            lock (Gate)
                File.AppendAllText(AppPaths.Log, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss}  {message}{Environment.NewLine}");
        }
        catch { /* 记日志失败不影响主流程 */ }
    }

    public static void Warn(string message) => Write("! " + message);
}
