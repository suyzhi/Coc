using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using Coc.Core;
using Coc.Platform;
using Coc.Services;
using WinForms = System.Windows.Forms;

namespace Coc.UI;

public partial class TranslateWindow : Window
{
    public static TranslateWindow Shared { get; } = new();

    public TranslateViewModel Vm { get; } = new();

    private bool _closing;
    private bool _allowClose;
    /// <summary>窗口是否真正获得过焦点。没获得过焦点时的 Deactivated 不应该触发自动关闭，
    /// 否则在别的进程抢焦点 / 无法激活的环境下窗口会一闪就没。</summary>
    private bool _everActivated;
    private bool _draggingWidth;
    private double _dragStartX;
    private double _dragStartWidth;

    private TranslateWindow()
    {
        InitializeComponent();
        DataContext = Vm;

        Vm.FocusRequested += selectAll => Dispatcher.BeginInvoke(() => FocusInput(selectAll));
        Vm.PropertyChanged += (_, e) =>
        {
            switch (e.PropertyName)
            {
                case nameof(TranslateViewModel.ModeIcon):
                    UpdateModeIcon();
                    break;
                case nameof(TranslateViewModel.Mode):
                    UpdateModeText();
                    break;
                case nameof(TranslateViewModel.Input):
                    // 视图模型改动原文（划词 / 截图 / 清空）时同步到输入框
                    if (InputBox.Text != Vm.Input) InputBox.Text = Vm.Input;
                    break;
            }
        };

        SourceLangCombo.ItemsSource = BuildLanguageItems();
        TargetLangCombo.ItemsSource = BuildLanguageItems();

        Loaded += (_, _) => ApplySettings();
        Activated += OnActivated;
        Deactivated += OnDeactivated;
        PreviewKeyDown += OnPreviewKeyDown;
        Closing += (_, e) =>
        {
            if (_allowClose) return;
            e.Cancel = true;
            HidePanel();
        };
    }

    // ---------- 语言下拉 ----------

    private sealed class LangItem
    {
        public Language Value { get; init; }
        public string Label { get; set; } = "";
        public override string ToString() => Label;
    }

    private static List<LangItem> BuildLanguageItems()
    {
        var list = new List<LangItem> { new() { Value = Coc.Core.Language.Auto, Label = "自动检测" } };
        foreach (var l in Lang.Concrete) list.Add(new LangItem { Value = l, Label = l.DisplayName() });
        return list;
    }

    private bool _syncingLang;

    private void SyncLanguageCombos()
    {
        _syncingLang = true;
        var sources = (List<LangItem>)SourceLangCombo.ItemsSource;
        sources[0].Label = "自动检测";
        SourceLangCombo.SelectedIndex = Vm.SourceLang == Coc.Core.Language.Auto ? 0 : 1 + Array.IndexOf(Lang.Concrete, Vm.SourceLang);

        var targets = (List<LangItem>)TargetLangCombo.ItemsSource;
        targets[0].Label = "自动（" + Vm.CurrentTarget.DisplayName() + "）";
        TargetLangCombo.SelectedIndex = Vm.TargetLang == Coc.Core.Language.Auto ? 0 : 1 + Array.IndexOf(Lang.Concrete, Vm.TargetLang);

        SourceLangCombo.Items.Refresh();
        TargetLangCombo.Items.Refresh();
        _syncingLang = false;
    }

    private void SourceLang_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_syncingLang || SourceLangCombo.SelectedItem is not LangItem item) return;
        if (Vm.SourceLang == item.Value) return;
        Vm.GoToLanguage(item.Value, isSource: true);
        SyncLanguageCombos();
    }

    private void TargetLang_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_syncingLang || TargetLangCombo.SelectedItem is not LangItem item) return;
        if (Vm.TargetLang == item.Value) return;
        Vm.GoToLanguage(item.Value, isSource: false);
        SyncLanguageCombos();
    }

    // ---------- 生命周期 / 设置 ----------

    public void ApplySettings()
    {
        Width = Math.Clamp(AppSettings.Shared.Data.WindowWidth, 340, 1000);
        Vm.FontSize = AppSettings.Shared.Data.FontSize;
        ContentScroll.MaxHeight = Math.Max(200, AppSettings.Shared.Data.MaxWindowHeight - 38);
    }

    private void UpdateModeIcon() => ModeIconPath.Data = Icons.Geometry(Vm.ModeIcon);

    private void UpdateModeText() => ModeTitleText.Text = Vm.ModeTitle;

    private void OnActivated(object? sender, EventArgs e) => _everActivated = true;

    private void OnDeactivated(object? sender, EventArgs e)
    {
        if (!_everActivated) return;
        if (!AppSettings.Shared.Data.CloseOnDeactivate || Vm.Pinned) return;
        Dispatcher.BeginInvoke(new Action(() =>
        {
            if (!IsVisible || IsActive || Vm.Pinned) return;
            HidePanel();
        }), System.Windows.Threading.DispatcherPriority.ApplicationIdle);
    }

    private void EnsureHandle()
    {
        var helper = new System.Windows.Interop.WindowInteropHelper(this);
        if (helper.Handle == IntPtr.Zero) helper.EnsureHandle();
        WindowFocus.SetOwnHandle(helper.Handle);
    }

    // ---------- 显示 / 隐藏 ----------

    /// <summary>显示翻译窗口；text 为空则只打开窗口不翻译。</summary>
    public void ShowPanel(string text, TranslateMode mode, bool translate = true, string? hint = null)
    {
        Log.Write($"[win] ShowPanel mode={mode} textLen={text.Length}");
        WindowFocus.Remember();
        var wasVisible = IsVisible;
        ApplySettings();
        Vm.Load(text, mode, translate);
        if (hint is not null) Vm.Hint = hint;
        SyncLanguageCombos();
        EnsureHandle();
        if (!(wasVisible && Vm.Pinned)) PositionFor(mode);
        Present();
        Log.Write($"[win] after Present: IsVisible={IsVisible} IsActive={IsActive} Opacity={Opacity} W={Width} H={ActualHeight}");
        Vm.RequestFocus(selectAll: mode == TranslateMode.Input);
    }

    /// <summary>仅打开窗口（输入翻译），可选择保留上次的内容。</summary>
    public void ShowInput()
    {
        WindowFocus.Remember();
        var wasVisible = IsVisible;
        ApplySettings();
        if (!AppSettings.Shared.Data.KeepInputOnReopen) Vm.Load("", TranslateMode.Input, translateNow: false);
        else Vm.Mode = TranslateMode.Input;
        SyncLanguageCombos();
        EnsureHandle();
        if (!(wasVisible && Vm.Pinned)) PositionFor(TranslateMode.Input);
        Present();
        Vm.RequestFocus(selectAll: true);
    }

    public void ToggleInput()
    {
        if (IsVisible && Vm.Mode == TranslateMode.Input) HidePanel();
        else ShowInput();
    }

    private void Present()
    {
        _closing = false;
        var shownNow = false;
        if (!IsVisible)
        {
            Opacity = 0;
            Show();
            shownNow = true;
        }
        Topmost = true;
        // 只有新出现的窗口才重置"是否获得过焦点"；复用时保留
        if (shownNow) _everActivated = false;
        Activate();
        if (IsActive) _everActivated = true;
        BeginAnimation(OpacityProperty, new DoubleAnimation(Opacity, 1, TimeSpan.FromMilliseconds(160))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        });
    }

    public void HidePanel()
    {
        Log.Write($"[win] HidePanel IsVisible={IsVisible} closing={_closing} pinned={Vm.Pinned} everActivated={_everActivated}");
        if (!IsVisible || _closing) return;
        Vm.CancelAll();
        Speaker.Shared.Stop();
        SaveOrigin();
        _closing = true;
        var anim = new DoubleAnimation(Opacity, 0, TimeSpan.FromMilliseconds(110))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseIn },
        };
        anim.Completed += (_, _) =>
        {
            _closing = false;
            Hide();
            Opacity = 1;
        };
        BeginAnimation(OpacityProperty, anim);
        WindowFocus.Restore();
    }

    public void CloseForReal()
    {
        _allowClose = true;
        Close();
    }

    private void PositionFor(TranslateMode mode)
    {
        var s = AppSettings.Shared.Data;
        var cursor = Native.CursorPosition();
        var screen = WinForms.Screen.FromPoint(new System.Drawing.Point(cursor.X, cursor.Y));
        var wa = screen.WorkingArea;
        var setting = mode == TranslateMode.Input ? s.InputWindowPosition : s.WindowPosition;

        var scale = VisualTreeHelper.GetDpi(this).DpiScaleX;
        if (scale <= 0) scale = 1;
        var physWidth = (int)(Math.Max(340, s.WindowWidth) * scale);

        int x, y;
        switch (setting)
        {
            case WindowPosition.Center:
                x = wa.Left + (wa.Width - physWidth) / 2;
                y = wa.Top + (int)(wa.Height * 0.16);
                break;
            case WindowPosition.Last:
                if (s.LastWindowOrigin is { Count: 2 })
                {
                    x = (int)s.LastWindowOrigin[0];
                    y = (int)s.LastWindowOrigin[1];
                }
                else
                {
                    x = wa.Left + (wa.Width - physWidth) / 2;
                    y = wa.Top + (int)(wa.Height * 0.16);
                }
                break;
            default:
                x = cursor.X + 12;
                y = cursor.Y - 12;
                break;
        }

        var bounds = WinForms.Screen.FromPoint(new System.Drawing.Point(
            Math.Clamp(x, wa.Left, wa.Right - 1),
            Math.Clamp(y, wa.Top, wa.Bottom - 1))).WorkingArea;
        x = Math.Clamp(x, bounds.Left + 4, Math.Max(bounds.Left + 4, bounds.Right - physWidth - 4));
        y = Math.Clamp(y, bounds.Top + 4, Math.Max(bounds.Top + 4, bounds.Bottom - 120));

        Native.MoveWindowPhysical(this, x, y);
    }

    private void SaveOrigin()
    {
        if (!IsVisible) return;
        var r = Native.PhysicalBounds(this);
        AppSettings.Shared.Data.LastWindowOrigin = [r.Left, r.Top];
    }

    private void FocusInput(bool selectAll)
    {
        InputBox.Focus();
        if (selectAll) InputBox.SelectAll();
        else InputBox.CaretIndex = InputBox.Text.Length;
    }

    // ---------- 键盘 ----------

    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        var mods = Keyboard.Modifiers;
        var key = e.Key == Key.System ? e.SystemKey : e.Key;

        if (key == Key.Escape)
        {
            if (Speaker.Shared.SpeakingId is not null) { Speaker.Shared.Stop(); e.Handled = true; return; }
            HidePanel();
            e.Handled = true;
            return;
        }

        if (mods == ModifierKeys.Control)
        {
            switch (key)
            {
                case Key.W: HidePanel(); e.Handled = true; return;
                case Key.P: Vm.Pinned = !Vm.Pinned; e.Handled = true; return;
                case Key.R: Vm.RetryAll(); e.Handled = true; return;
                case Key.S: Vm.ToggleFavorite(); e.Handled = true; return;
                case Key.K: Vm.ClearInput(); e.Handled = true; return;
                case Key.L: Vm.RequestFocus(selectAll: true); e.Handled = true; return;
                case Key.Y: SettingsWindow.Shared.ShowAndActivate(); e.Handled = true; return;
                case Key.OemComma: SettingsWindow.Shared.ShowAndActivate(); e.Handled = true; return;
                case >= Key.D1 and <= Key.D9:
                    Vm.CopyResult(key - Key.D1);
                    e.Handled = true;
                    return;
            }
        }
    }

    private void InputBox_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter && (Keyboard.Modifiers & ModifierKeys.Shift) == 0)
        {
            e.Handled = true;
            Vm.Translate();
        }
    }

    private void InputBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        if (Vm.Input != InputBox.Text) Vm.Input = InputBox.Text;
    }

    private void Toolbar_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ClickCount == 2) return;
        try { DragMove(); } catch { }
    }

    private void ResizeGrip_MouseDown(object sender, MouseButtonEventArgs e)
    {
        _draggingWidth = true;
        _dragStartX = e.GetPosition(this).X;
        _dragStartWidth = Width;
        ((UIElement)sender).CaptureMouse();
        MouseMove += ResizeGrip_MouseMove;
        MouseUp += ResizeGrip_MouseUp;
    }

    private void ResizeGrip_MouseMove(object sender, MouseEventArgs e)
    {
        if (!_draggingWidth) return;
        Width = Math.Clamp(_dragStartWidth + (e.GetPosition(this).X - _dragStartX), 340, 1000);
    }

    private void ResizeGrip_MouseUp(object sender, MouseButtonEventArgs e)
    {
        if (!_draggingWidth) return;
        _draggingWidth = false;
        MouseMove -= ResizeGrip_MouseMove;
        MouseUp -= ResizeGrip_MouseUp;
        Mouse.Capture(null);
        AppSettings.Shared.Data.WindowWidth = Width;
    }

    // ---------- 命令 ----------

    private static ServiceResult? ResultOf(object sender) => (sender as FrameworkElement)?.DataContext as ServiceResult;

    private void Pin_Click(object sender, RoutedEventArgs e) => Vm.Pinned = !Vm.Pinned;

    private void Favorite_Click(object sender, RoutedEventArgs e) => Vm.ToggleFavorite();

    private void History_Click(object sender, RoutedEventArgs e) => HistoryWindow.Shared.ShowAndActivate();

    private void Settings_Click(object sender, RoutedEventArgs e) => SettingsWindow.Shared.ShowAndActivate();

    private void Close_Click(object sender, RoutedEventArgs e) => HidePanel();

    private void Clear_Click(object sender, RoutedEventArgs e) => Vm.ClearInput();

    private void CopySource_Click(object sender, RoutedEventArgs e)
    {
        if (Vm.Input.Length == 0) return;
        Clipboards.SetText(Vm.Input);
        Toast.Show("已复制原文", "copy");
    }

    private void SpeakSource_Click(object sender, RoutedEventArgs e)
    {
        if (Vm.Input.Length == 0) return;
        Speaker.Shared.Toggle(Vm.Input, Vm.Detected ?? LanguageDetector.Detect(Vm.Input), "source");
    }

    private void Translate_Click(object sender, RoutedEventArgs e) => Vm.Translate();

    private void Swap_Click(object sender, RoutedEventArgs e)
    {
        Vm.SwapLanguages();
        SyncLanguageCombos();
    }

    private void SpeakResult_Click(object sender, RoutedEventArgs e)
    {
        var r = ResultOf(sender);
        if (r is null || r.Text.Length == 0) return;
        Speaker.Shared.Toggle(r.Text, Vm.CurrentTarget, r.Id.ToString());
    }

    private void CopyResult_Click(object sender, RoutedEventArgs e)
    {
        var r = ResultOf(sender);
        if (r is null || r.Text.Length == 0) return;
        Clipboards.SetText(r.Text);
        Toast.Show($"已复制「{r.Config.Name}」的结果", "copy");
    }

    private void RetryResult_Click(object sender, RoutedEventArgs e)
    {
        if (ResultOf(sender) is { } r) Vm.Run(r);
    }

    private void Collapse_Click(object sender, RoutedEventArgs e)
    {
        if (ResultOf(sender) is { } r) Vm.ToggleCollapse(r);
    }
}
