using System.ComponentModel;
using System.Runtime.CompilerServices;
using Coc.Core.Models;

namespace Coc.App.Translate;

/// <summary>单个翻译服务在翻译面板中的实时运行状态。</summary>
public sealed class ServiceResult : INotifyPropertyChanged
{
    private string _text = "";
    private string _reasoning = "";
    private string? _error;
    private bool _loading;
    private bool _collapsed;
    private bool _started;

    public ServiceConfig Config { get; }
    public Guid Id => Config.Id;

    internal CancellationTokenSource? Cts { get; set; }

    public string Text
    {
        get => _text;
        set { if (_text != value) { _text = value; OnPropertyChanged(); } }
    }

    public string Reasoning
    {
        get => _reasoning;
        set { if (_reasoning != value) { _reasoning = value; OnPropertyChanged(); } }
    }

    public string? Error
    {
        get => _error;
        set { if (_error != value) { _error = value; OnPropertyChanged(); } }
    }

    public bool Loading
    {
        get => _loading;
        set { if (_loading != value) { _loading = value; OnPropertyChanged(); } }
    }

    public bool Collapsed
    {
        get => _collapsed;
        set { if (_collapsed != value) { _collapsed = value; OnPropertyChanged(); } }
    }

    public bool Started
    {
        get => _started;
        set { if (_started != value) { _started = value; OnPropertyChanged(); } }
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    public ServiceResult(ServiceConfig config)
    {
        Config = config;
        _collapsed = config.ManualTrigger;
    }

    public void CancelTask()
    {
        try { Cts?.Cancel(); } catch { }
        Cts?.Dispose();
        Cts = null;
    }

    public void Reset()
    {
        CancelTask();
        Text = "";
        Reasoning = "";
        Error = null;
        Loading = false;
        Started = false;
    }

    private void OnPropertyChanged([CallerMemberName] string? name = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}
