using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Runtime.CompilerServices;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Core.Text;
using Coc.Services;
using Coc.Platform.Clipboard;

namespace Coc.App.Translate;

/// <summary>翻译主面板核心状态机（支持多服务并发流式输出、按需触发、分栏对比、自动复制与历史收藏）。</summary>
public sealed class TranslationViewModel : INotifyPropertyChanged
{
    private string _input = "";
    private Language _sourceLang = Language.Auto;
    private Language _targetLang = Language.Auto;
    private Language? _detected;
    private Guid? _selectedServiceId;
    private bool _pinned;
    private bool _favorite;
    private TranslateMode _mode = TranslateMode.Input;
    private string? _hint;
    private bool _busy;

    private Guid? _historyId;
    private bool _autoCopied;

    private readonly AppSettings _settingsStore;
    private readonly HistoryStore _historyStore;
    private readonly ITranslationClient _translator;
    private readonly Action<string> _copyToClipboard;
    private readonly Action<string, string> _showToast;
    private readonly Action<Action> _dispatchToUi;

    public ObservableCollection<ServiceResult> Results { get; } = [];
    public TranslateRequest? LastRequest { get; private set; }

    public event PropertyChangedEventHandler? PropertyChanged;
    public event Action? StateUpdated;

    public string Input
    {
        get => _input;
        set { if (_input != value) { _input = value; OnPropertyChanged(); } }
    }

    public Language SourceLang
    {
        get => _sourceLang;
        set { if (_sourceLang != value) { _sourceLang = value; OnPropertyChanged(); OnPropertyChanged(nameof(EffectiveSource)); OnPropertyChanged(nameof(CurrentTarget)); } }
    }

    public Language TargetLang
    {
        get => _targetLang;
        set { if (_targetLang != value) { _targetLang = value; OnPropertyChanged(); OnPropertyChanged(nameof(CurrentTarget)); } }
    }

    public Language? Detected
    {
        get => _detected;
        set { if (_detected != value) { _detected = value; OnPropertyChanged(); OnPropertyChanged(nameof(EffectiveSource)); OnPropertyChanged(nameof(CurrentTarget)); } }
    }

    public Guid? SelectedServiceId
    {
        get => _selectedServiceId;
        set { if (_selectedServiceId != value) { _selectedServiceId = value; OnPropertyChanged(); OnPropertyChanged(nameof(ActiveResult)); OnPropertyChanged(nameof(ActiveResultIndex)); } }
    }

    public bool Pinned
    {
        get => _pinned;
        set { if (_pinned != value) { _pinned = value; OnPropertyChanged(); } }
    }

    public bool Favorite
    {
        get => _favorite;
        set { if (_favorite != value) { _favorite = value; OnPropertyChanged(); } }
    }

    public TranslateMode Mode
    {
        get => _mode;
        set { if (_mode != value) { _mode = value; OnPropertyChanged(); } }
    }

    public string? Hint
    {
        get => _hint;
        set { if (_hint != value) { _hint = value; OnPropertyChanged(); } }
    }

    public bool Busy
    {
        get => _busy;
        set { if (_busy != value) { _busy = value; OnPropertyChanged(); } }
    }

    public SettingsData Settings => _settingsStore.Data;

    public TranslationViewModel(
        AppSettings? settingsStore = null,
        HistoryStore? historyStore = null,
        ITranslationClient? translator = null,
        Action<string>? copyToClipboard = null,
        Action<string, string>? showToast = null,
        Action<Action>? dispatchToUi = null)
    {
        _settingsStore = settingsStore ?? AppSettings.Shared;
        _historyStore = historyStore ?? HistoryStore.Shared;
        _translator = translator ?? DefaultTranslationClient.Shared;
        _copyToClipboard = copyToClipboard ?? ClipboardService.Copy;
        _showToast = showToast ?? ((_, _) => { });
        _dispatchToUi = dispatchToUi ?? (action => action());

        RebuildServices();
        _settingsStore.ServicesChanged += () => _dispatchToUi(RebuildServices);
    }

    public void RebuildServices()
    {
        var enabled = _settingsStore.EnabledServices;
        var old = Results.ToDictionary(r => r.Id);
        var next = new List<ServiceResult>(enabled.Count);

        foreach (var cfg in enabled)
        {
            if (old.TryGetValue(cfg.Id, out var existing) && existing.Config.Equals(cfg))
            {
                next.Add(existing);
            }
            else
            {
                if (old.TryGetValue(cfg.Id, out var stale)) stale.CancelTask();
                next.Add(new ServiceResult(cfg.Clone()));
            }
        }

        foreach (var kv in old)
        {
            if (!next.Any(n => n.Id == kv.Key)) kv.Value.CancelTask();
        }

        Results.Clear();
        foreach (var item in next) Results.Add(item);
        EnsureValidSelection();
        OnPropertyChanged(nameof(ActiveResult));
        OnPropertyChanged(nameof(ActiveResultIndex));
        StateUpdated?.Invoke();
    }

    public ServiceResult? ActiveResult =>
        (SelectedServiceId is Guid id ? Results.FirstOrDefault(r => r.Id == id) : null)
        ?? Results.FirstOrDefault();

    public int? ActiveResultIndex
    {
        get
        {
            var active = ActiveResult;
            if (active is null) return null;
            for (var i = 0; i < Results.Count; i++)
            {
                if (Results[i].Id == active.Id) return i;
            }
            return null;
        }
    }

    private void EnsureValidSelection(bool preferAuto = false)
    {
        if (!preferAuto && SelectedServiceId is Guid id && Results.Any(r => r.Id == id))
            return;

        SelectedServiceId = (Results.FirstOrDefault(r => !r.Config.ManualTrigger) ?? Results.FirstOrDefault())?.Id;
    }

    public void SelectService(ServiceResult r)
    {
        SelectedServiceId = r.Id;
        if (!r.Started && LastRequest is not null)
        {
            Run(r);
        }
        StateUpdated?.Invoke();
    }

    public void SelectAdjacentService(int delta)
    {
        if (Results.Count == 0) return;
        var current = ActiveResultIndex ?? 0;
        var next = (current + delta % Results.Count + Results.Count) % Results.Count;
        SelectService(Results[next]);
    }

    public Language EffectiveSource => SourceLang == Language.Auto ? (Detected ?? Language.Auto) : SourceLang;

    public Language ResolvedTarget(Language detected) =>
        LanguageExtensions.ResolveTarget(detected, TargetLang, Settings.PrimaryLanguage, Settings.SecondaryLanguage);

    public Language CurrentTarget =>
        ResolvedTarget(SourceLang == Language.Auto ? (Detected ?? LanguageDetector.Detect(Input)) : SourceLang);

    public void SwapLanguages()
    {
        var src = EffectiveSource == Language.Auto ? LanguageDetector.Detect(Input) : EffectiveSource;
        var tgt = CurrentTarget;
        SourceLang = tgt;
        TargetLang = src;
        Translate();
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
        foreach (var r in Results)
        {
            r.Reset();
            r.Collapsed = r.Config.ManualTrigger;
        }
        EnsureValidSelection(preferAuto: true);
        if (translateNow && !string.IsNullOrWhiteSpace(text))
        {
            Translate();
        }
        else
        {
            StateUpdated?.Invoke();
        }
    }

    public void Translate()
    {
        var text = Input.Trim();
        CancelAll();
        if (string.IsNullOrEmpty(text))
        {
            StateUpdated?.Invoke();
            return;
        }

        Hint = null;
        var det = LanguageDetector.Detect(text);
        Detected = det;
        var from = SourceLang;
        var to = ResolvedTarget(from == Language.Auto ? det : from);
        var req = new TranslateRequest(text, from, det, to, TextProcessor.IsWordLike(text));

        LastRequest = req;
        _autoCopied = false;
        _historyId = Guid.NewGuid();
        Favorite = false;
        EnsureValidSelection();

        foreach (var r in Results)
        {
            r.Reset();
            var shouldRun = !r.Config.ManualTrigger ||
                            r.Id == SelectedServiceId ||
                            (Settings.SplitCompareMode && !r.Collapsed);
            if (shouldRun) Run(r, req);
        }
        StateUpdated?.Invoke();
    }

    public void Run(ServiceResult r, TranslateRequest? req = null)
    {
        var targetReq = req ?? LastRequest;
        if (targetReq is null) return;

        r.Reset();
        r.Started = true;
        r.Loading = true;
        r.Collapsed = false;

        var cts = new CancellationTokenSource();
        r.Cts = cts;
        var ct = cts.Token;

        _ = Task.Run(async () =>
        {
            try
            {
                await foreach (var ev in _translator.StreamAsync(r.Config, targetReq, ct).ConfigureAwait(false))
                {
                    if (ct.IsCancellationRequested) return;
                    _dispatchToUi(() =>
                    {
                        if (ct.IsCancellationRequested) return;
                        switch (ev.Kind)
                        {
                            case TranslationEventKind.Delta:
                                r.Text += ev.Text;
                                break;
                            case TranslationEventKind.Full:
                                r.Text = ev.Text;
                                break;
                            case TranslationEventKind.Reasoning:
                                r.Reasoning += ev.Text;
                                break;
                        }
                        StateUpdated?.Invoke();
                    });
                }

                if (ct.IsCancellationRequested) return;
                _dispatchToUi(() =>
                {
                    if (ct.IsCancellationRequested) return;
                    r.Text = r.Text.Trim();
                    r.Loading = false;
                    ServiceFinished(r);
                    StateUpdated?.Invoke();
                });
            }
            catch (OperationCanceledException)
            {
            }
            catch (Exception ex)
            {
                if (ct.IsCancellationRequested) return;
                _dispatchToUi(() =>
                {
                    if (ct.IsCancellationRequested) return;
                    r.Loading = false;
                    r.Error = ex.Message;
                    ServiceFinished(r);
                    StateUpdated?.Invoke();
                });
            }
        }, ct);
    }

    public void RetryAll()
    {
        if (LastRequest is null)
        {
            Translate();
            return;
        }
        foreach (var r in Results.Where(x => x.Started || !x.Config.ManualTrigger))
        {
            Run(r);
        }
    }

    public void CancelAll()
    {
        foreach (var r in Results)
        {
            r.CancelTask();
            r.Loading = false;
        }
    }

    private void ServiceFinished(ServiceResult r)
    {
        if (Settings.AutoCopyFirstResult && !_autoCopied && r.Error is null && !string.IsNullOrEmpty(r.Text))
        {
            var firstStarted = Results.FirstOrDefault(x => x.Started);
            if (ReferenceEquals(firstStarted, r))
            {
                _autoCopied = true;
                _copyToClipboard(r.Text);
            }
        }
        SaveHistory();
    }

    private void SaveHistory()
    {
        if (LastRequest is null || _historyId is null || Mode == TranslateMode.History) return;
        var done = Results.Where(x => x.Started && x.Error is null && !string.IsNullOrEmpty(x.Text)).ToList();
        if (done.Count == 0) return;

        var item = new HistoryItem
        {
            Id = _historyId.Value,
            Date = DateTimeOffset.Now,
            Source = LastRequest.Text,
            From = LastRequest.From == Language.Auto ? LastRequest.Detected : LastRequest.From,
            To = LastRequest.To,
            Results = done.Select(x => new HistoryItem.ResultItem(x.Config.Name, x.Text)).ToList(),
            Favorite = Favorite,
            Mode = Mode.ToRawValue()
        };
        _historyStore.Upsert(item, Settings.HistoryEnabled, Settings.HistoryLimit);
    }

    public void ToggleFavorite()
    {
        if (_historyId is null)
        {
            _showToast("还没有可收藏的翻译结果", "info");
            return;
        }
        if (!_historyStore.Items.Any(x => x.Id == _historyId.Value)) SaveHistory();
        Favorite = !Favorite;
        _historyStore.SetFavorite(_historyId.Value, Favorite);
        _showToast(Favorite ? "已收藏" : "已取消收藏", Favorite ? "star" : "info");
    }

    public void CopyResult(int index)
    {
        if (index >= 0 && index < Results.Count && !string.IsNullOrEmpty(Results[index].Text))
        {
            _copyToClipboard(Results[index].Text);
            _showToast($"已复制「{Results[index].Config.Name}」的结果", "ok");
            return;
        }

        var nonEmpty = Results.Where(r => !string.IsNullOrEmpty(r.Text)).ToList();
        if (index >= 0 && index < nonEmpty.Count)
        {
            _copyToClipboard(nonEmpty[index].Text);
            _showToast($"已复制「{nonEmpty[index].Config.Name}」的结果", "ok");
        }
    }

    public void CopyActiveResult()
    {
        var active = ActiveResult;
        if (active is null || string.IsNullOrEmpty(active.Text)) return;
        _copyToClipboard(active.Text);
        _showToast($"已复制「{active.Config.Name}」的结果", "ok");
    }

    public void ClearInput()
    {
        CancelAll();
        Input = "";
        Detected = null;
        LastRequest = null;
        foreach (var r in Results)
        {
            r.Reset();
            r.Collapsed = r.Config.ManualTrigger;
        }
        StateUpdated?.Invoke();
    }

    private void OnPropertyChanged([CallerMemberName] string? name = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}
