using System.Collections.ObjectModel;
using Coc.Core;
using Coc.Platform;
using Coc.Services;

namespace Coc.UI;

public enum TranslateMode { Selection, Input, Screenshot, Clipboard, History }

public static class TranslateModeInfo
{
    public static string Title(this TranslateMode m) => m switch
    {
        TranslateMode.Selection => "划词翻译",
        TranslateMode.Input => "输入翻译",
        TranslateMode.Screenshot => "截图翻译",
        TranslateMode.Clipboard => "剪贴板翻译",
        TranslateMode.History => "历史记录",
        _ => "输入翻译",
    };

    public static string Icon(this TranslateMode m) => m switch
    {
        TranslateMode.Selection => "cursor",
        TranslateMode.Input => "keyboard",
        TranslateMode.Screenshot => "shot",
        TranslateMode.Clipboard => "clipboard",
        TranslateMode.History => "history",
        _ => "keyboard",
    };
}

public sealed class ServiceResult : ObservableBase
{
    private string _text = "";
    private string _reasoning = "";
    private string? _error;
    private bool _loading;
    private bool _started;
    private bool _collapsed;

    public ServiceConfig Config { get; }
    public Guid Id => Config.Id;

    public ServiceResult(ServiceConfig config)
    {
        Config = config;
        _collapsed = config.ManualTrigger;
    }

    public string Text { get => _text; set => Set(ref _text, value); }
    public string Reasoning { get => _reasoning; set => Set(ref _reasoning, value); }
    public string? Error { get => _error; set { if (Set(ref _error, value)) { Raise(nameof(HasError)); Raise(nameof(ShowBody)); } } }
    public bool Loading { get => _loading; set { if (Set(ref _loading, value)) Raise(nameof(ShowSkeleton)); } }
    public bool Started { get => _started; set { if (Set(ref _started, value)) Raise(nameof(ShowBody)); } }
    public bool Collapsed { get => _collapsed; set { if (Set(ref _collapsed, value)) Raise(nameof(ShowBody)); } }

    public bool HasError => !string.IsNullOrEmpty(_error);
    public bool ShowBody => !_collapsed;
    public bool ShowSkeleton => _loading && string.IsNullOrEmpty(_text);
    public bool HasReasoning => !string.IsNullOrEmpty(_reasoning);

    public CancellationTokenSource? Cts;

    public void Reset()
    {
        try { Cts?.Cancel(); } catch { }
        Cts?.Dispose();
        Cts = null;
        Text = "";
        Reasoning = "";
        Error = null;
        Loading = false;
        Started = false;
        Raise(nameof(HasReasoning));
    }

    public void NoteReasoning()
    {
        Raise(nameof(HasReasoning));
        Raise(nameof(ShowSkeleton));
    }
}

public sealed class TranslateViewModel : ObservableBase
{
    private string _input = "";
    private Language _sourceLang = Language.Auto;
    private Language _targetLang = Language.Auto;
    private Language? _detected;
    private bool _pinned;
    private bool _favorite;
    private TranslateMode _mode = TranslateMode.Input;
    private string? _hint;
    private bool _busy;
    private double _fontSize = 14;

    public ObservableCollection<ServiceResult> Results { get; } = [];

    public TranslateViewModel()
    {
        RebuildServices();
        AppSettings.Shared.Changed += () => RebuildServices();
        _fontSize = AppSettings.Shared.Data.FontSize;
    }

    public SettingsData Settings => AppSettings.Shared.Data;

    public string Input { get => _input; set { if (Set(ref _input, value)) { Raise(nameof(HasInput)); Raise(nameof(InputPlaceholderVisible)); } } }
    public bool HasInput => !string.IsNullOrEmpty(_input);
    public bool InputPlaceholderVisible => string.IsNullOrEmpty(_input);

    public Language SourceLang
    {
        get => _sourceLang;
        set { if (Set(ref _sourceLang, value)) { Raise(nameof(SourceLangLabel)); Raise(nameof(DetectedVisible)); } }
    }

    public Language TargetLang
    {
        get => _targetLang;
        set { if (Set(ref _targetLang, value)) { Raise(nameof(TargetLangLabel)); } }
    }

    public Language? Detected
    {
        get => _detected;
        set { if (Set(ref _detected, value)) { Raise(nameof(DetectedLabel)); Raise(nameof(DetectedVisible)); } }
    }

    public bool DetectedVisible => _detected is not null && _sourceLang == Language.Auto;
    public string DetectedLabel => _detected?.DisplayName() ?? "";

    public bool Pinned { get => _pinned; set => Set(ref _pinned, value); }
    public bool Favorite { get => _favorite; set => Set(ref _favorite, value); }
    public TranslateMode Mode { get => _mode; set { if (Set(ref _mode, value)) { Raise(nameof(ModeTitle)); Raise(nameof(ModeIcon)); } } }
    public string ModeTitle => _mode.Title();
    public string ModeIcon => _mode.Icon();
    public string? Hint { get => _hint; set { if (Set(ref _hint, value)) Raise(nameof(HintVisible)); } }
    public bool HintVisible => !string.IsNullOrEmpty(_hint);
    public bool Busy { get => _busy; set => Set(ref _busy, value); }
    public double FontSize { get => _fontSize; set => Set(ref _fontSize, value); }

    public bool ResultsEmpty => Results.Count == 0;

    public string SourceLangLabel => _sourceLang == Language.Auto ? "自动检测" : _sourceLang.DisplayName();
    public string TargetLangLabel => _targetLang == Language.Auto ? CurrentTarget.DisplayName() : _targetLang.DisplayName();

    public Language EffectiveSource => _sourceLang == Language.Auto ? (_detected ?? Language.Auto) : _sourceLang;

    public Language ResolvedTarget(Language detected)
    {
        if (_targetLang != Language.Auto) return _targetLang;
        var primary = Settings.PrimaryLanguage;
        var secondary = Settings.SecondaryLanguage;
        return SameFamily(detected, primary) ? secondary : primary;
    }

    public static bool SameFamily(Language a, Language b)
    {
        if (a == b) return true;
        bool zh(Language l) => l is Language.ZhHans or Language.ZhHant;
        return zh(a) && zh(b);
    }

    public Language CurrentTarget => ResolvedTarget(_sourceLang == Language.Auto
        ? (_detected ?? LanguageDetector.Detect(_input))
        : _sourceLang);

    private TranslateRequest? _lastRequest;
    private Guid? _historyId;
    private bool _autoCopied;

    /// <summary>服务配置变化时重建结果卡片（保留已有结果）。</summary>
    public void RebuildServices()
    {
        var enabled = AppSettings.Shared.EnabledServices;
        var old = Results.ToDictionary(r => r.Id, r => r);
        var keep = new List<ServiceResult>();
        foreach (var cfg in enabled)
        {
            if (old.TryGetValue(cfg.Id, out var existing) && existing.Config.SameAs(cfg)) keep.Add(existing);
            else
            {
                if (old.TryGetValue(cfg.Id, out var stale)) stale.Reset();
                keep.Add(new ServiceResult(cfg));
            }
        }
        Results.Clear();
        foreach (var r in keep) Results.Add(r);
        Raise(nameof(ResultsEmpty));
    }

    public void Load(string text, TranslateMode mode, bool translateNow = true)
    {
        CancelAll();
        Mode = mode;
        Input = text;
        Hint = null;
        Detected = null;
        _historyId = null;
        Favorite = false;
        foreach (var r in Results) { r.Reset(); r.Collapsed = r.Config.ManualTrigger; }
        if (translateNow && !string.IsNullOrWhiteSpace(text)) Translate();
    }

    public void Translate()
    {
        var text = _input.Trim();
        CancelAll();
        if (text.Length == 0) return;
        Hint = null;
        var det = LanguageDetector.Detect(text);
        Detected = det;
        var from = _sourceLang;
        var to = ResolvedTarget(from == Language.Auto ? det : from);
        var req = new TranslateRequest
        {
            Text = text, From = from, Detected = det, To = to,
            IsWord = TextProcessor.IsWordLike(text),
        };
        _lastRequest = req;
        _autoCopied = false;
        _historyId = Guid.NewGuid();
        Favorite = false;
        Raise(nameof(TargetLangLabel));
        foreach (var r in Results)
        {
            r.Reset();
            if (!r.Config.ManualTrigger || !r.Collapsed) Run(r, req);
        }
    }

    public void Run(ServiceResult r, TranslateRequest? req = null)
    {
        req ??= _lastRequest;
        if (req is null) return;
        r.Reset();
        r.Started = true;
        r.Loading = true;
        r.Collapsed = false;
        var cts = new CancellationTokenSource();
        r.Cts = cts;
        var request = req;

        _ = Task.Run(async () =>
        {
            try
            {
                await foreach (var ev in TranslatorHub.Stream(r.Config, request, cts.Token))
                {
                    if (cts.IsCancellationRequested) return;
                    switch (ev)
                    {
                        case TranslationEvent.Delta d:
                            AppendOnUi(r, d.Text, false);
                            break;
                        case TranslationEvent.Reasoning g:
                            AppendOnUi(r, g.Text, true);
                            break;
                        case TranslationEvent.Full f:
                            SetOnUi(r, f.Text, false);
                            break;
                    }
                }
                if (cts.IsCancellationRequested) return;
                OnUi(() =>
                {
                    r.Text = r.Text.Trim();
                    r.Loading = false;
                    ServiceFinished(r);
                });
            }
            catch (OperationCanceledException) { }
            catch (Exception ex)
            {
                if (cts.IsCancellationRequested) return;
                OnUi(() =>
                {
                    r.Loading = false;
                    r.Error = ex is TranslateException ? ex.Message : ex.Message;
                    ServiceFinished(r);
                });
            }
        });
    }

    private static void OnUi(Action a)
    {
        var dispatcher = System.Windows.Application.Current?.Dispatcher;
        if (dispatcher is null || dispatcher.CheckAccess()) a();
        else dispatcher.BeginInvoke(a);
    }

    private static void AppendOnUi(ServiceResult r, string text, bool reasoning)
    {
        OnUi(() =>
        {
            if (reasoning) { r.Reasoning += text; r.NoteReasoning(); }
            else { r.Text += text; }
        });
    }

    private static void SetOnUi(ServiceResult r, string text, bool reasoning)
    {
        OnUi(() =>
        {
            if (reasoning) { r.Reasoning = text; r.NoteReasoning(); }
            else r.Text = text;
        });
    }

    public void RetryAll()
    {
        if (_lastRequest is null) { Translate(); return; }
        foreach (var r in Results) if (r.Started || !r.Config.ManualTrigger) Run(r);
    }

    public void ToggleCollapse(ServiceResult r)
    {
        if (r.Collapsed && !r.Started && _lastRequest is not null) Run(r);
        else r.Collapsed = !r.Collapsed;
    }

    public void CancelAll()
    {
        foreach (var r in Results)
        {
            try { r.Cts?.Cancel(); } catch { }
            r.Loading = false;
        }
    }

    private void ServiceFinished(ServiceResult r)
    {
        if (Settings.AutoCopyFirstResult && !_autoCopied && r.Error is null && r.Text.Length > 0)
        {
            var first = Results.FirstOrDefault(x => x.Started);
            if (ReferenceEquals(first, r))
            {
                _autoCopied = true;
                Clipboards.SetText(r.Text);
            }
        }
        SaveHistory();
    }

    private void SaveHistory()
    {
        if (_lastRequest is null || _historyId is null || _mode == TranslateMode.History) return;
        var done = Results.Where(r => r.Started && r.Error is null && r.Text.Length > 0).ToList();
        if (done.Count == 0) return;
        var item = new HistoryItem
        {
            Id = _historyId.Value,
            Date = DateTimeOffset.Now,
            Source = _lastRequest.Text,
            From = _lastRequest.EffectiveFrom,
            To = _lastRequest.To,
            Results = done.Select(r => new HistoryItem.Result { Service = r.Config.Name, Text = r.Text }).ToList(),
            Favorite = Favorite,
            Mode = _mode.ToString().ToLowerInvariant(),
        };
        HistoryStore.Shared.Upsert(item);
    }

    public void ToggleFavorite()
    {
        if (_historyId is null)
        {
            Toast.Show("还没有可收藏的翻译结果", "star");
            return;
        }
        if (!HistoryStore.Shared.Items.Any(x => x.Id == _historyId.Value)) SaveHistory();
        Favorite = !Favorite;
        HistoryStore.Shared.SetFavorite(_historyId.Value, Favorite);
        Toast.Show(Favorite ? "已收藏" : "已取消收藏", "star");
    }

    public void CopyResult(int index)
    {
        var list = Results.Where(r => r.Text.Length > 0).ToList();
        if (index < 0 || index >= list.Count) return;
        Clipboards.SetText(list[index].Text);
        Toast.Show($"已复制「{list[index].Config.Name}」的结果", "copy");
    }

    public void ClearInput()
    {
        CancelAll();
        Input = "";
        Detected = null;
        _lastRequest = null;
        foreach (var r in Results) { r.Reset(); r.Collapsed = r.Config.ManualTrigger; }
        RequestFocus(selectAll: true);
    }

    // ---- 焦点请求（window 层订阅） ----

    public event Action<bool>? FocusRequested;

    public void RequestFocus(bool selectAll)
    {
        FocusRequested?.Invoke(selectAll);
    }

    public void SwapLanguages()
    {
        var src = EffectiveSource == Language.Auto ? LanguageDetector.Detect(_input) : EffectiveSource;
        var tgt = CurrentTarget;
        SourceLang = tgt;
        TargetLang = src;
        Translate();
    }

    public void GoToLanguage(Language lang, bool isSource)
    {
        if (isSource)
        {
            if (SourceLang == lang) return;
            SourceLang = lang;
        }
        else
        {
            if (TargetLang == lang) return;
            TargetLang = lang;
        }
        if (!string.IsNullOrWhiteSpace(_input)) Translate();
    }
}
