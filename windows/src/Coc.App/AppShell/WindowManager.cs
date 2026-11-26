using Coc.App.Components;
using Coc.App.History;
using Coc.App.Settings;
using Coc.App.Translate;
using Coc.App.Welcome;
using Coc.Core.Models;
using Coc.Platform.Selection;

namespace Coc.App.AppShell;

public enum SettingsTab
{
    General,
    Services,
    Shortcuts,
    Advanced
}

/// <summary>统一管理应用的全部窗口生命周期（翻译面板、偏好设置、历史记录、欢迎引导）。</summary>
public sealed class WindowManager
{
    private TranslateWindow? _translateWindow;
    private SettingsWindow? _settingsWindow;
    private HistoryWindow? _historyWindow;
    private WelcomeWindow? _welcomeWindow;

    public TranslateWindow TranslateWindow
    {
        get
        {
            if (_translateWindow is null)
            {
                _translateWindow = new TranslateWindow();
                _translateWindow.OpenSettingsRequested += () => OpenSettings();
                _translateWindow.OpenHistoryRequested += OpenHistory;
                SelectionReader.OwnSelectionProvider = () => _translateWindow.GetOwnSelection();
            }
            return _translateWindow;
        }
    }

    public void ShowInput() => TranslateWindow.ShowInput();

    public void ToggleInputWindow()
    {
        if (TranslateWindow.IsVisible && TranslateWindow.ViewModel.Mode == TranslateMode.Input)
        {
            TranslateWindow.CloseAnimated();
        }
        else
        {
            TranslateWindow.ShowInput();
        }
    }

    public void OpenSettings(SettingsTab? tab = null)
    {
        if (_settingsWindow is null || !_settingsWindow.IsLoaded)
        {
            _settingsWindow = new SettingsWindow(OpenHistory, OpenWelcome);
            _settingsWindow.Closed += (_, _) => _settingsWindow = null;
        }
        if (tab is SettingsTab t) _settingsWindow.SelectTab(t);
        _settingsWindow.Show();
        if (_settingsWindow.WindowState == System.Windows.WindowState.Minimized)
            _settingsWindow.WindowState = System.Windows.WindowState.Normal;
        _settingsWindow.Activate();
    }

    public void OpenHistory()
    {
        if (_historyWindow is null || !_historyWindow.IsLoaded)
        {
            _historyWindow = new HistoryWindow(item =>
            {
                TranslateWindow.ShowTranslate(item.Source, TranslateMode.History);
            });
            _historyWindow.Closed += (_, _) => _historyWindow = null;
        }
        _historyWindow.Show();
        if (_historyWindow.WindowState == System.Windows.WindowState.Minimized)
            _historyWindow.WindowState = System.Windows.WindowState.Normal;
        _historyWindow.Activate();
    }

    public void OpenWelcome()
    {
        if (_welcomeWindow is null || !_welcomeWindow.IsLoaded)
        {
            _welcomeWindow = new WelcomeWindow(() =>
            {
                _welcomeWindow?.Close();
                Toast.Show("选中任意文本，按 Alt+D 试试", "ok");
            });
            _welcomeWindow.Closed += (_, _) => _welcomeWindow = null;
        }
        _welcomeWindow.Show();
        _welcomeWindow.Activate();
    }
}
