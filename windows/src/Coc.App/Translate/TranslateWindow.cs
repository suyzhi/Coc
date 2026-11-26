using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Threading;
using Coc.App.Components;
using Coc.App.Theme;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Clipboard;
using Coc.Platform.Speech;
using Coc.Platform.Win32;
using Screen = System.Windows.Forms.Screen;

namespace Coc.App.Translate;

/// <summary>
/// Coc Windows 原生浮动毛玻璃翻译主面板（单栏聚焦 / 双栏分栏对比 / 流式 Markdown / 自动高度 / 快捷键路由）。
/// </summary>
public sealed class TranslateWindow : Window
{
    public TranslationViewModel ViewModel { get; }
    public event Action? OpenSettingsRequested;
    public event Action? OpenHistoryRequested;

    private readonly Border _cardBorder;
    private readonly ScaleTransform _scaleTransform;
    private readonly TranslateTransform _translateTransform;

    private readonly TextBlock _modeBadgeText;
    private readonly TextBlock _sourceLangLabel;
    private readonly TextBlock _targetLangLabel;
    private readonly Button _pinBtn;
    private readonly Button _favBtn;

    private readonly TextBox _inputBox;
    private readonly TextBlock _placeholderText;
    private readonly StackPanel _sourceQuickActions;
    private readonly Border _hintBanner;
    private readonly TextBlock _hintText;

    private readonly Border _tabBarDivider;
    private readonly Grid _tabBarContainer;
    private readonly StackPanel _tabStrip;
    private readonly Button _splitBtn;

    private readonly ScrollViewer _resultScroll;
    private readonly ContentControl _resultHost;

    private readonly Border _footerDivider;
    private readonly Grid _footerBar;
    private readonly Button _speakBtn;
    private readonly Button _copyBtn;
    private readonly Button _retryBtn;

    private readonly DispatcherTimer _resizeDebounce;
    private readonly DispatcherTimer _copiedResetTimer;

    private IntPtr _previousForegroundHwnd;
    private bool _closing;
    private bool _contextMenuOpen;
    private bool _copiedFeedback;
    private bool _updatingInputFromVm;
    private bool _isResizingWidth;
    private Point _resizeStartScreen;
    private double _resizeStartWidth;
    private RichTextBox? _lastFocusedResultBox;

    private readonly StageInsets _insets = StageInsets.Translate;

    public TranslateWindow(TranslationViewModel? vm = null)
    {
        ViewModel = vm ?? new TranslationViewModel(
            showToast: (msg, kind) => Toast.Show(msg, kind),
            dispatchToUi: action => Dispatcher.BeginInvoke(action));

        Title = "Coc 翻译";
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        ResizeMode = ResizeMode.NoResize;
        Topmost = true;
        ShowInTaskbar = false;
        Width = PanelGeometry.PanelWidth(AppSettings.Shared.Data.WindowWidth, _insets);
        Height = 290;
        Opacity = 0;

        _scaleTransform = new ScaleTransform(0.95, 0.95);
        _translateTransform = new TranslateTransform(0, 12);
        var transformGroup = new TransformGroup();
        transformGroup.Children.Add(_scaleTransform);
        transformGroup.Children.Add(_translateTransform);

        // 1. 顶栏（模式标识 + 语言胶囊 + 控制按钮组）
        _modeBadgeText = new TextBlock
        {
            Text = "Coc",
            FontSize = 12,
            FontWeight = FontWeights.Bold,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText,
            VerticalAlignment = VerticalAlignment.Center
        };

        _sourceLangLabel = new TextBlock
        {
            Text = "自动检测",
            FontSize = 11.5,
            FontWeight = FontWeights.Medium,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText
        };
        _targetLangLabel = new TextBlock
        {
            Text = "简体中文",
            FontSize = 11.5,
            FontWeight = FontWeights.Medium,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText
        };

        var sourceLangBtn = MakeLangButton(_sourceLangLabel, isSource: true);
        var targetLangBtn = MakeLangButton(_targetLangLabel, isSource: false);
        var swapBtn = UiControls.IconButton("⇄", () => ViewModel.SwapLanguages(), "交换语言", size: 22, fontSize: 11);

        var langCapsule = new Border
        {
            CornerRadius = new CornerRadius(12),
            Padding = new Thickness(4, 2, 4, 2),
            Background = ThemePalette.PillTrackFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.8),
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(8, 0, 0, 0),
            Child = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Children = { sourceLangBtn, swapBtn, targetLangBtn }
            }
        };

        _pinBtn = UiControls.IconButton("📌", () =>
        {
            ViewModel.Pinned = !ViewModel.Pinned;
            RefreshHeaderControls();
        }, "钉住窗口（Ctrl+P）：失去焦点时不自动关闭", size: 26, fontSize: 11.5);

        _favBtn = UiControls.IconButton("☆", () =>
        {
            ViewModel.ToggleFavorite();
            RefreshHeaderControls();
        }, "收藏（Ctrl+S）", size: 26, fontSize: 13);

        var historyBtn = UiControls.IconButton("◷", () => OpenHistoryRequested?.Invoke(), "历史记录与收藏（Ctrl+Y）", size: 26, fontSize: 13);
        var settingsBtn = UiControls.IconButton("⚙", () => OpenSettingsRequested?.Invoke(), "偏好设置（Ctrl+,）", size: 26, fontSize: 13);
        var closeBtn = UiControls.IconButton("✕", CloseAnimated, "关闭（Esc）", size: 26, fontSize: 11);

        var controlPill = new Border
        {
            CornerRadius = new CornerRadius(14),
            Padding = new Thickness(3, 2, 3, 2),
            Background = ThemePalette.PillTrackFill,
            VerticalAlignment = VerticalAlignment.Center,
            Child = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Children = { _pinBtn, _favBtn, historyBtn, settingsBtn, closeBtn }
            }
        };

        var headerBar = new Grid
        {
            Height = 44,
            Background = Brushes.Transparent,
            Margin = new Thickness(14, 0, 12, 0)
        };
        headerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        headerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(_modeBadgeText, 0);
        Grid.SetColumn(langCapsule, 1);
        Grid.SetColumn(controlPill, 3);
        headerBar.Children.Add(_modeBadgeText);
        headerBar.Children.Add(langCapsule);
        headerBar.Children.Add(controlPill);
        headerBar.MouseLeftButtonDown += (_, e) =>
        {
            if (e.LeftButton == MouseButtonState.Pressed)
            {
                try { DragMove(); } catch { }
            }
        };

        // 2. 原文输入区
        _inputBox = new TextBox
        {
            FontFamily = UiControls.UiFont,
            FontSize = AppSettings.Shared.Data.FontSize + 1,
            Foreground = ThemePalette.PrimaryText,
            CaretBrush = ThemePalette.AccentBrush,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            MinHeight = 26,
            MaxHeight = 148,
            Padding = new Thickness(0, 2, 0, 2)
        };
        _inputBox.TextChanged += OnInputTextChanged;
        _inputBox.PreviewKeyDown += OnInputPreviewKeyDown;

        _placeholderText = new TextBlock
        {
            Text = "输入文本，回车翻译 · Shift+Enter 换行",
            FontFamily = UiControls.UiFont,
            FontSize = AppSettings.Shared.Data.FontSize + 0.5,
            Foreground = ThemePalette.TertiaryText,
            IsHitTestVisible = false,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(2, 0, 0, 0)
        };

        var inputOverlay = new Grid();
        inputOverlay.Children.Add(_placeholderText);
        inputOverlay.Children.Add(_inputBox);

        var speakSrcBtn = UiControls.IconButton("🔊", () =>
        {
            if (!string.IsNullOrWhiteSpace(ViewModel.Input))
                Speaker.Shared.Toggle(ViewModel.Input, ViewModel.Detected ?? LanguageDetector.Detect(ViewModel.Input), "source");
        }, "朗读原文", size: 24, fontSize: 11);
        var copySrcBtn = UiControls.IconButton("⧉", () =>
        {
            if (!string.IsNullOrEmpty(ViewModel.Input))
            {
                ClipboardService.Copy(ViewModel.Input);
                Toast.Show("已复制原文");
            }
        }, "复制原文", size: 24, fontSize: 11.5);
        var clearSrcBtn = UiControls.IconButton("✕", () =>
        {
            ViewModel.ClearInput();
            FocusInput(selectAll: true);
        }, "清空（Ctrl+K）", size: 24, fontSize: 10.5);

        _sourceQuickActions = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Visibility = Visibility.Collapsed,
            Margin = new Thickness(4, 0, 4, 0),
            Children = { speakSrcBtn, copySrcBtn, clearSrcBtn }
        };

        var translateOrb = new Button
        {
            Width = 30,
            Height = 30,
            Cursor = Cursors.Hand,
            ToolTip = "翻译（Enter）· 重试（Ctrl+R）",
            Template = UiControls.CreatePlainButtonTemplate(),
            Content = new Border
            {
                Width = 30,
                Height = 30,
                CornerRadius = new CornerRadius(15),
                Background = ThemePalette.AccentGradient,
                Effect = new DropShadowEffect
                {
                    Color = ThemePalette.AccentColor,
                    BlurRadius = 10,
                    ShadowDepth = 2,
                    Opacity = 0.35
                },
                Child = new TextBlock
                {
                    Text = "→",
                    FontSize = 14,
                    FontWeight = FontWeights.Bold,
                    Foreground = Brushes.White,
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center
                }
            }
        };
        translateOrb.Click += (_, _) => ViewModel.Translate();

        var inputRow = new Grid();
        inputRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        inputRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        inputRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(inputOverlay, 0);
        Grid.SetColumn(_sourceQuickActions, 1);
        Grid.SetColumn(translateOrb, 2);
        inputRow.Children.Add(inputOverlay);
        inputRow.Children.Add(_sourceQuickActions);
        inputRow.Children.Add(translateOrb);

        _hintText = new TextBlock
        {
            FontSize = 11.5,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.WarningBrush,
            TextWrapping = TextWrapping.Wrap
        };
        _hintBanner = new Border
        {
            Visibility = Visibility.Collapsed,
            Margin = new Thickness(0, 6, 0, 0),
            Child = _hintText
        };

        var sourceStrip = new Border
        {
            Padding = new Thickness(15, 10, 14, 10),
            Background = Brushes.Transparent,
            Child = new StackPanel { Children = { inputRow, _hintBanner } }
        };
        sourceStrip.MouseEnter += (_, _) => UpdateSourceHover(true);
        sourceStrip.MouseLeave += (_, _) => UpdateSourceHover(false);

        // 3. 服务标签栏 + 分栏开关
        _tabBarDivider = UiControls.OpticalHairline();
        _tabStrip = new StackPanel { Orientation = Orientation.Horizontal };
        var tabScroll = new ScrollViewer
        {
            HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden,
            VerticalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Content = _tabStrip
        };

        _splitBtn = UiControls.PillButton("⊞ 分栏", ToggleSplitMode, "切换单栏聚焦 / 分栏对比（Ctrl+\\）", padding: new Thickness(9, 4.5, 9, 4.5), cornerRadius: 11);
        _splitBtn.Margin = new Thickness(8, 0, 0, 0);

        _tabBarContainer = new Grid { Margin = new Thickness(13, 7, 13, 7) };
        _tabBarContainer.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        _tabBarContainer.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(tabScroll, 0);
        Grid.SetColumn(_splitBtn, 1);
        _tabBarContainer.Children.Add(tabScroll);
        _tabBarContainer.Children.Add(_splitBtn);

        // 4. 结果内容舞台
        _resultHost = new ContentControl();
        _resultScroll = new ScrollViewer
        {
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Content = _resultHost
        };

        // 5. 底部操作栏
        _footerDivider = UiControls.OpticalHairline();
        _speakBtn = UiControls.PillButton("🔊 朗读", SpeakCurrent, "朗读当前译文/原文", padding: new Thickness(11, 5, 11, 5), cornerRadius: 12);
        _copyBtn = UiControls.PillButton("⧉ 复制", CopyCurrentResult, "复制结果（Ctrl+1 / Ctrl+Shift+C）", padding: new Thickness(10, 5, 10, 5), cornerRadius: 12);
        _retryBtn = UiControls.PillButton("↻ 重试", RetryCurrent, "重试当前服务 · Ctrl+R 重试全部", padding: new Thickness(10, 5, 10, 5), cornerRadius: 12);

        var rightFooterPill = new Border
        {
            CornerRadius = new CornerRadius(14),
            Padding = new Thickness(3, 2, 3, 2),
            Background = ThemePalette.PillTrackFill,
            Child = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Children = { _copyBtn, _retryBtn }
            }
        };

        // 右下角水平宽度拖拽手柄
        var resizeGrip = new Border
        {
            Width = 10,
            Height = 20,
            Cursor = Cursors.SizeWE,
            Background = Brushes.Transparent,
            ToolTip = "拖动调整窗口宽度",
            Margin = new Thickness(6, 0, -4, 0),
            Child = new TextBlock
            {
                Text = "⋮",
                FontSize = 11,
                Foreground = ThemePalette.TertiaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            }
        };
        resizeGrip.MouseLeftButtonDown += OnResizeGripDown;
        resizeGrip.MouseMove += OnResizeGripMove;
        resizeGrip.MouseLeftButtonUp += OnResizeGripUp;

        _footerBar = new Grid { Margin = new Thickness(13, 7, 13, 8) };
        _footerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        _footerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        _footerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        _footerBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(_speakBtn, 0);
        Grid.SetColumn(rightFooterPill, 2);
        Grid.SetColumn(resizeGrip, 3);
        _footerBar.Children.Add(_speakBtn);
        _footerBar.Children.Add(rightFooterPill);
        _footerBar.Children.Add(resizeGrip);

        // 组合主面板
        var mainGrid = new Grid();
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Header
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Hairline
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Source
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Hairline
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // TabBar
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Hairline
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) }); // Result
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Footer divider
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); // Footer

        var div1 = UiControls.OpticalHairline();
        var div3 = UiControls.OpticalHairline();

        Grid.SetRow(headerBar, 0);
        Grid.SetRow(div1, 1);
        Grid.SetRow(sourceStrip, 2);
        Grid.SetRow(_tabBarDivider, 3);
        Grid.SetRow(_tabBarContainer, 4);
        Grid.SetRow(div3, 5);
        Grid.SetRow(_resultScroll, 6);
        Grid.SetRow(_footerDivider, 7);
        Grid.SetRow(_footerBar, 8);

        mainGrid.Children.Add(headerBar);
        mainGrid.Children.Add(div1);
        mainGrid.Children.Add(sourceStrip);
        mainGrid.Children.Add(_tabBarDivider);
        mainGrid.Children.Add(_tabBarContainer);
        mainGrid.Children.Add(div3);
        mainGrid.Children.Add(_resultScroll);
        mainGrid.Children.Add(_footerDivider);
        mainGrid.Children.Add(_footerBar);

        _cardBorder = new Border
        {
            CornerRadius = new CornerRadius(18),
            Background = ThemePalette.GlassCardBackground,
            BorderBrush = ThemePalette.GlassCardBorder,
            BorderThickness = new Thickness(1),
            Margin = new Thickness(_insets.Horizontal, _insets.Top, _insets.Horizontal, _insets.Bottom),
            RenderTransformOrigin = new Point(0.5, 0.85),
            RenderTransform = transformGroup,
            Effect = new DropShadowEffect
            {
                Color = Colors.Black,
                BlurRadius = 26,
                ShadowDepth = 8,
                Opacity = ThemePalette.IsDark ? 0.55 : 0.22
            },
            Child = mainGrid
        };

        Content = _cardBorder;

        _resizeDebounce = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(35) };
        _resizeDebounce.Tick += (_, _) =>
        {
            _resizeDebounce.Stop();
            SyncWindowHeight();
        };

        _copiedResetTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1200) };
        _copiedResetTimer.Tick += (_, _) =>
        {
            _copiedResetTimer.Stop();
            _copiedFeedback = false;
            RefreshFooter();
        };

        ViewModel.StateUpdated += RefreshAll;
        ViewModel.PropertyChanged += (_, _) => Dispatcher.BeginInvoke(RefreshHeaderAndInput);
        Speaker.Shared.SpeakingChanged += _ => Dispatcher.BeginInvoke(RefreshFooter);
        AppSettings.Shared.Changed += () => Dispatcher.BeginInvoke(() =>
        {
            _inputBox.FontSize = AppSettings.Shared.Data.FontSize + 1;
            if (!_isResizingWidth)
            {
                Width = PanelGeometry.PanelWidth(AppSettings.Shared.Data.WindowWidth, _insets);
            }
            RefreshAll();
        });

        PreviewKeyDown += OnWindowPreviewKeyDown;
        Deactivated += OnWindowDeactivated;
        Closing += (_, e) =>
        {
            e.Cancel = true;
            CloseAnimated();
        };

        RefreshAll();
    }

    public string? GetOwnSelection()
    {
        if (!IsVisible) return null;
        if (_inputBox.IsKeyboardFocusWithin && !string.IsNullOrEmpty(_inputBox.SelectedText))
            return _inputBox.SelectedText;
        if (_lastFocusedResultBox is not null && !_lastFocusedResultBox.Selection.IsEmpty)
            return _lastFocusedResultBox.Selection.Text;
        return null;
    }

    public void ShowTranslate(string text, TranslateMode mode, bool translate = true, string? hint = null)
    {
        RememberPreviousForeground();
        var wasVisible = IsVisible;
        ViewModel.Load(text, mode, translate);
        ViewModel.Hint = hint;
        RefreshAll();
        if (!(wasVisible && ViewModel.Pinned))
        {
            PositionFor(mode);
        }
        PresentAnimated();
        FocusInput(selectAll: mode == TranslateMode.Input);
    }

    public void ShowInput()
    {
        RememberPreviousForeground();
        var keep = AppSettings.Shared.Data.KeepInputOnReopen;
        if (!keep)
        {
            ViewModel.Load("", TranslateMode.Input, translateNow: false);
        }
        else
        {
            ViewModel.Mode = TranslateMode.Input;
        }
        RefreshAll();
        if (!(IsVisible && ViewModel.Pinned))
        {
            PositionFor(TranslateMode.Input);
        }
        PresentAnimated();
        FocusInput(selectAll: true);
    }

    public void CloseAnimated()
    {
        if (!IsVisible || _closing) return;
        _closing = true;
        ViewModel.CancelAll();
        Speaker.Shared.Stop();
        SaveOrigin();

        var dur = TimeSpan.FromMilliseconds(160);
        var ease = new CubicEase { EasingMode = EasingMode.EaseIn };
        var fade = new DoubleAnimation(Opacity, 0, dur) { EasingFunction = ease };
        fade.Completed += (_, _) =>
        {
            if (!_closing) return;
            _closing = false;
            Hide();
            RestorePreviousForeground();
        };
        BeginAnimation(OpacityProperty, fade);
        _scaleTransform.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(1.0, 0.94, dur) { EasingFunction = ease });
        _scaleTransform.BeginAnimation(ScaleTransform.ScaleYProperty, new DoubleAnimation(1.0, 0.94, dur) { EasingFunction = ease });
        _translateTransform.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(0, 10, dur) { EasingFunction = ease });
    }

    private void PresentAnimated()
    {
        _closing = false;
        if (!IsVisible)
        {
            Opacity = 0;
            _scaleTransform.ScaleX = 0.94;
            _scaleTransform.ScaleY = 0.94;
            _translateTransform.Y = 12;
            Show();
        }
        Activate();
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd != IntPtr.Zero) NativeMethods.SetForegroundWindow(hwnd);

        ScheduleHeightSync();

        var dur = TimeSpan.FromMilliseconds(210);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        BeginAnimation(OpacityProperty, new DoubleAnimation(Opacity, 1, dur) { EasingFunction = ease });
        _scaleTransform.BeginAnimation(ScaleTransform.ScaleXProperty, new DoubleAnimation(_scaleTransform.ScaleX, 1.0, dur) { EasingFunction = ease });
        _scaleTransform.BeginAnimation(ScaleTransform.ScaleYProperty, new DoubleAnimation(_scaleTransform.ScaleY, 1.0, dur) { EasingFunction = ease });
        _translateTransform.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(_translateTransform.Y, 0, dur) { EasingFunction = ease });
    }

    private void RememberPreviousForeground()
    {
        var fg = NativeMethods.GetForegroundWindow();
        if (fg == IntPtr.Zero) return;
        NativeMethods.GetWindowThreadProcessId(fg, out var pid);
        if ((int)pid != Environment.ProcessId)
        {
            _previousForegroundHwnd = fg;
        }
    }

    private void RestorePreviousForeground()
    {
        if (_previousForegroundHwnd != IntPtr.Zero && NativeMethods.IsWindowVisible(_previousForegroundHwnd))
        {
            NativeMethods.SetForegroundWindow(_previousForegroundHwnd);
        }
    }

    private void PositionFor(TranslateMode mode)
    {
        var s = AppSettings.Shared.Data;
        var posMode = mode == TranslateMode.Input ? s.InputWindowPosition : s.WindowPosition;
        NativeMethods.GetCursorPos(out var pt);
        var screen = Screen.FromPoint(new System.Drawing.Point(pt.X, pt.Y));

        var source = PresentationSource.FromVisual(this);
        var dpiX = source?.CompositionTarget?.TransformToDevice.M11 ?? GetSystemDpiScale();
        var dpiY = source?.CompositionTarget?.TransformToDevice.M22 ?? dpiX;

        var wa = screen.WorkingArea;
        var workAreaDip = new Rect(wa.Left / dpiX, wa.Top / dpiY, wa.Width / dpiX, wa.Height / dpiY);
        var mouseDip = new Point(pt.X / dpiX, pt.Y / dpiY);

        var frame = PanelGeometry.InitialFrame(
            s.WindowWidth,
            Math.Max(Height, 260),
            s.MaxWindowHeight,
            posMode,
            mouseDip,
            workAreaDip,
            s.LastWindowOrigin,
            _insets);

        Left = frame.Left;
        Top = frame.Top;
        Width = frame.Width;
        Height = frame.Height;
    }

    private void SaveOrigin()
    {
        if (!IsVisible) return;
        var frame = new Rect(Left, Top, Width, Height);
        AppSettings.Shared.Data.LastWindowOrigin = PanelGeometry.VisibleOrigin(frame, _insets);
        AppSettings.Shared.NotifyChanged();
    }

    private void ScheduleHeightSync()
    {
        _resizeDebounce.Stop();
        _resizeDebounce.Start();
    }

    private void SyncWindowHeight()
    {
        if (!IsVisible || _closing || _isResizingWidth) return;

        var s = AppSettings.Shared.Data;
        var cardWidth = Math.Max(PanelGeometry.MinCardWidth, Width - _insets.Horizontal * 2);

        _resultHost.Measure(new Size(Math.Max(200, cardWidth - 4), double.PositiveInfinity));
        var resultDesired = Math.Max(_resultHost.DesiredSize.Height, 68);
        var inputDesired = Math.Min(148, Math.Max(28, _inputBox.ExtentHeight + 8));
        var hintHeight = _hintBanner.Visibility == Visibility.Visible ? 26 : 0;
        var chromeHeight = 44 + 22 + inputDesired + hintHeight + (ViewModel.Results.Count > 0 ? 44 : 0);
        var footerHeight = ViewModel.Results.Count > 0 ? 48 : 0;
        var totalHeight = _insets.Top + chromeHeight + resultDesired + footerHeight + _insets.Bottom;

        var source = PresentationSource.FromVisual(this);
        var dpiX = source?.CompositionTarget?.TransformToDevice.M11 ?? 1.0;
        var dpiY = source?.CompositionTarget?.TransformToDevice.M22 ?? 1.0;
        var screen = Screen.FromPoint(new System.Drawing.Point((int)((Left + Width / 2) * dpiX), (int)((Top + 40) * dpiY)));
        var wa = screen.WorkingArea;
        var waDip = new Rect(wa.Left / dpiX, wa.Top / dpiY, wa.Width / dpiX, wa.Height / dpiY);

        var next = PanelGeometry.ResizedFrame(new Rect(Left, Top, Width, Height), totalHeight, s.MaxWindowHeight, waDip, _insets);
        if (next is Rect r)
        {
            Top = r.Top;
            Height = r.Height;
        }
    }

    private void OnWindowDeactivated(object? sender, EventArgs e)
    {
        if (_closing || _contextMenuOpen || ViewModel.Pinned || !AppSettings.Shared.Data.CloseOnDeactivate)
            return;

        // 延迟 70ms 检查，避免打开下拉语言菜单瞬间误关闭
        Dispatcher.BeginInvoke(DispatcherPriority.Background, async () =>
        {
            await Task.Delay(70);
            if (!IsActive && !_contextMenuOpen && !ViewModel.Pinned && AppSettings.Shared.Data.CloseOnDeactivate)
            {
                CloseAnimated();
            }
        });
    }

    private void OnWindowPreviewKeyDown(object sender, KeyEventArgs e)
    {
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        var cmd = TranslateKeyRouter.Resolve(key, Keyboard.Modifiers);
        if (cmd is null) return;

        switch (cmd.Value.Kind)
        {
            case TranslatePanelCommandKind.Escape:
                if (Speaker.Shared.SpeakingId is not null)
                {
                    Speaker.Shared.Stop();
                }
                else
                {
                    CloseAnimated();
                }
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.SelectAdjacentService:
                ViewModel.SelectAdjacentService(cmd.Value.Parameter);
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.CopyActiveResult:
                ViewModel.CopyActiveResult();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.Close:
                CloseAnimated();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.TogglePin:
                ViewModel.Pinned = !ViewModel.Pinned;
                RefreshHeaderControls();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.RetryAll:
                ViewModel.RetryAll();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.ToggleFavorite:
                ViewModel.ToggleFavorite();
                RefreshHeaderControls();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.ClearInput:
                ViewModel.ClearInput();
                FocusInput(selectAll: true);
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.FocusInput:
                FocusInput(selectAll: true);
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.ToggleSplitCompare:
                ToggleSplitMode();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.OpenSettings:
                OpenSettingsRequested?.Invoke();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.OpenHistory:
                OpenHistoryRequested?.Invoke();
                e.Handled = true;
                break;
            case TranslatePanelCommandKind.CopyResult:
                ViewModel.CopyResult(cmd.Value.Parameter);
                e.Handled = true;
                break;
        }
    }

    private void OnInputPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter && Keyboard.Modifiers == ModifierKeys.None)
        {
            e.Handled = true;
            ViewModel.Translate();
        }
    }

    private void OnInputTextChanged(object sender, TextChangedEventArgs e)
    {
        _placeholderText.Visibility = string.IsNullOrEmpty(_inputBox.Text) ? Visibility.Visible : Visibility.Collapsed;
        if (!_updatingInputFromVm)
        {
            ViewModel.Input = _inputBox.Text;
        }
        ScheduleHeightSync();
    }

    private void FocusInput(bool selectAll)
    {
        Dispatcher.BeginInvoke(DispatcherPriority.Input, () =>
        {
            _inputBox.Focus();
            Keyboard.Focus(_inputBox);
            if (selectAll)
                _inputBox.SelectAll();
            else
                _inputBox.CaretIndex = _inputBox.Text.Length;
        });
    }

    private void UpdateSourceHover(bool hovering)
    {
        _sourceQuickActions.Visibility = hovering && !string.IsNullOrEmpty(ViewModel.Input)
            ? Visibility.Visible
            : Visibility.Collapsed;
    }

    private Button MakeLangButton(TextBlock label, bool isSource)
    {
        var border = new Border
        {
            CornerRadius = new CornerRadius(9),
            Padding = new Thickness(7, 3, 7, 3),
            Background = Brushes.Transparent,
            Child = label
        };
        var btn = new Button
        {
            Content = border,
            Cursor = Cursors.Hand,
            Template = UiControls.CreatePlainButtonTemplate()
        };
        btn.MouseEnter += (_, _) => border.Background = ThemePalette.HoverFill;
        btn.MouseLeave += (_, _) => border.Background = Brushes.Transparent;
        btn.Click += (_, _) => OpenLanguageMenu(btn, isSource);
        return btn;
    }

    private void OpenLanguageMenu(Button anchor, bool isSource)
    {
        var menu = new ContextMenu();
        menu.Opened += (_, _) => _contextMenuOpen = true;
        menu.Closed += (_, _) => _contextMenuOpen = false;

        var autoTitle = isSource
            ? (ViewModel.Detected is Language d ? $"自动检测（{d.DisplayName()}）" : "自动检测")
            : $"自动（{ViewModel.CurrentTarget.DisplayName()}）";

        var autoItem = new MenuItem { Header = autoTitle, IsChecked = (isSource ? ViewModel.SourceLang : ViewModel.TargetLang) == Coc.Core.Languages.Language.Auto };
        autoItem.Click += (_, _) => ChooseLanguage(isSource, Coc.Core.Languages.Language.Auto);
        menu.Items.Add(autoItem);
        menu.Items.Add(new Separator());

        foreach (var lang in LanguageExtensions.Concrete)
        {
            var current = isSource ? ViewModel.SourceLang : ViewModel.TargetLang;
            var item = new MenuItem { Header = lang.DisplayName(), IsChecked = current == lang };
            item.Click += (_, _) => ChooseLanguage(isSource, lang);
            menu.Items.Add(item);
        }

        menu.PlacementTarget = anchor;
        menu.Placement = PlacementMode.Bottom;
        menu.IsOpen = true;
    }

    private void ChooseLanguage(bool isSource, Language lang)
    {
        if (isSource)
        {
            if (ViewModel.SourceLang == lang) return;
            ViewModel.SourceLang = lang;
        }
        else
        {
            if (ViewModel.TargetLang == lang) return;
            ViewModel.TargetLang = lang;
        }
        RefreshHeaderAndInput();
        if (!string.IsNullOrWhiteSpace(ViewModel.Input)) ViewModel.Translate();
    }

    private void ToggleSplitMode()
    {
        AppSettings.Shared.Data.SplitCompareMode = !AppSettings.Shared.Data.SplitCompareMode;
        AppSettings.Shared.NotifyChanged();
        RefreshAll();
    }

    private void RefreshAll()
    {
        RefreshHeaderAndInput();
        RefreshTabBar();
        RefreshResultStage();
        RefreshFooter();
        ScheduleHeightSync();
    }

    private void RefreshHeaderAndInput()
    {
        _modeBadgeText.Text = ViewModel.Busy ? $"{ViewModel.Mode.ShortTitle()} …" : ViewModel.Mode.ShortTitle();

        _sourceLangLabel.Text = ViewModel.SourceLang == Coc.Core.Languages.Language.Auto
            ? (ViewModel.Detected is Language d ? $"自动 ({d.DisplayName()})" : "自动检测")
            : ViewModel.SourceLang.DisplayName();

        _targetLangLabel.Text = ViewModel.TargetLang == Coc.Core.Languages.Language.Auto
            ? $"✦ {ViewModel.CurrentTarget.DisplayName()}"
            : ViewModel.TargetLang.DisplayName();

        if (_inputBox.Text != ViewModel.Input)
        {
            _updatingInputFromVm = true;
            _inputBox.Text = ViewModel.Input;
            _updatingInputFromVm = false;
        }
        _placeholderText.Visibility = string.IsNullOrEmpty(_inputBox.Text) ? Visibility.Visible : Visibility.Collapsed;

        if (!string.IsNullOrEmpty(ViewModel.Hint))
        {
            _hintText.Text = "ℹ " + ViewModel.Hint;
            _hintBanner.Visibility = Visibility.Visible;
        }
        else
        {
            _hintBanner.Visibility = Visibility.Collapsed;
        }

        RefreshHeaderControls();
    }

    private void RefreshHeaderControls()
    {
        UpdateIconState(_pinBtn, ViewModel.Pinned, ThemePalette.AccentBrush, ViewModel.Pinned ? "📌" : "📍");
        UpdateIconState(_favBtn, ViewModel.Favorite, ThemePalette.GoldBrush, ViewModel.Favorite ? "★" : "☆");
    }

    private static void UpdateIconState(Button btn, bool active, SolidColorBrush tint, string glyph)
    {
        if (btn.Content is Border b && b.Child is TextBlock tb)
        {
            tb.Text = glyph;
            tb.Foreground = active ? tint : ThemePalette.SecondaryText;
            b.Background = active
                ? new SolidColorBrush(Color.FromArgb(0x28, tint.Color.R, tint.Color.G, tint.Color.B))
                : Brushes.Transparent;
        }
    }

    private void RefreshTabBar()
    {
        var hasResults = ViewModel.Results.Count > 0;
        _tabBarDivider.Visibility = hasResults ? Visibility.Visible : Visibility.Collapsed;
        _tabBarContainer.Visibility = hasResults ? Visibility.Visible : Visibility.Collapsed;
        _footerDivider.Visibility = hasResults ? Visibility.Visible : Visibility.Collapsed;
        _footerBar.Visibility = hasResults ? Visibility.Visible : Visibility.Collapsed;

        if (!hasResults) return;

        var splitMode = AppSettings.Shared.Data.SplitCompareMode;
        _splitBtn.Visibility = ViewModel.Results.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
        if (_splitBtn.Content is Border sb && sb.Child is TextBlock stb)
        {
            sb.Background = splitMode
                ? new SolidColorBrush(Color.FromArgb(0x28, ThemePalette.AccentColor.R, ThemePalette.AccentColor.G, ThemePalette.AccentColor.B))
                : ThemePalette.SubtleFill;
            sb.BorderBrush = splitMode ? ThemePalette.AccentBrush : ThemePalette.CardBorder;
            stb.Foreground = splitMode ? ThemePalette.AccentBrush : ThemePalette.PrimaryText;
        }

        _tabStrip.Children.Clear();
        var active = ViewModel.ActiveResult;
        foreach (var item in ViewModel.Results)
        {
            var isSelected = active?.Id == item.Id && !splitMode;
            var (accentStart, _) = ThemePalette.ServiceColors(item.Config.Type);

            UIElement indicator;
            if (item.Loading)
            {
                indicator = new TextBlock
                {
                    Text = "◌",
                    FontSize = 11,
                    Foreground = ThemePalette.AccentBrush,
                    VerticalAlignment = VerticalAlignment.Center
                };
            }
            else if (item.Error is not null)
            {
                indicator = new Border
                {
                    Width = 7,
                    Height = 7,
                    CornerRadius = new CornerRadius(3.5),
                    Background = ThemePalette.DangerBrush,
                    VerticalAlignment = VerticalAlignment.Center
                };
            }
            else if (item.Config.ManualTrigger && !item.Started)
            {
                indicator = new TextBlock
                {
                    Text = "✦",
                    FontSize = 9.5,
                    Foreground = ThemePalette.TertiaryText,
                    VerticalAlignment = VerticalAlignment.Center
                };
            }
            else
            {
                indicator = UiControls.ServiceDot(item.Config.Type, 7);
            }

            var label = new TextBlock
            {
                Text = item.Config.Name,
                FontSize = 12,
                FontWeight = isSelected ? FontWeights.SemiBold : FontWeights.Medium,
                FontFamily = UiControls.UiFont,
                Foreground = isSelected
                    ? ThemePalette.PrimaryText
                    : (item.Config.ManualTrigger && !item.Started ? ThemePalette.TertiaryText : ThemePalette.SecondaryText),
                Margin = new Thickness(6, 0, 0, 0),
                VerticalAlignment = VerticalAlignment.Center
            };

            var pillBorder = new Border
            {
                CornerRadius = new CornerRadius(12),
                Padding = new Thickness(10, 5, 10, 5),
                Margin = new Thickness(0, 0, 4, 0),
                Background = isSelected
                    ? new SolidColorBrush(Color.FromArgb(ThemePalette.IsDark ? (byte)0x30 : (byte)0x22, accentStart.R, accentStart.G, accentStart.B))
                    : Brushes.Transparent,
                BorderBrush = isSelected
                    ? new SolidColorBrush(Color.FromArgb(0x66, accentStart.R, accentStart.G, accentStart.B))
                    : Brushes.Transparent,
                BorderThickness = new Thickness(0.9),
                Child = new StackPanel
                {
                    Orientation = Orientation.Horizontal,
                    Children = { indicator, label }
                }
            };

            var captured = item;
            var btn = new Button
            {
                Content = pillBorder,
                Cursor = Cursors.Hand,
                Template = UiControls.CreatePlainButtonTemplate(),
                ToolTip = captured.Config.ManualTrigger && !captured.Started
                    ? $"{captured.Config.Name}（点击立即请求）"
                    : captured.Config.Name
            };
            btn.MouseEnter += (_, _) =>
            {
                if (!isSelected) pillBorder.Background = ThemePalette.SubtleFill;
            };
            btn.MouseLeave += (_, _) =>
            {
                if (!isSelected) pillBorder.Background = Brushes.Transparent;
            };
            btn.Click += (_, _) =>
            {
                if (splitMode)
                {
                    if (captured.Config.ManualTrigger && !captured.Started)
                    {
                        ViewModel.Run(captured);
                    }
                    else
                    {
                        AppSettings.Shared.Data.SplitCompareMode = false;
                        AppSettings.Shared.NotifyChanged();
                        ViewModel.SelectService(captured);
                    }
                }
                else
                {
                    ViewModel.SelectService(captured);
                }
            };
            _tabStrip.Children.Add(btn);
        }
    }

    private void RefreshResultStage()
    {
        var fontSize = AppSettings.Shared.Data.FontSize;

        if (ViewModel.Results.Count == 0)
        {
            var stack = new StackPanel
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(24)
            };
            stack.Children.Add(new TextBlock
            {
                Text = "还没有启用翻译服务",
                FontSize = 13,
                Foreground = ThemePalette.SecondaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 0, 0, 10)
            });
            stack.Children.Add(UiControls.PillButton("去添加服务", () => OpenSettingsRequested?.Invoke(), prominent: true));
            _resultHost.Content = stack;
            return;
        }

        if (AppSettings.Shared.Data.SplitCompareMode)
        {
            _resultHost.Content = BuildSplitCompareView(fontSize);
            return;
        }

        if (ViewModel.ActiveResult is ServiceResult active)
        {
            _resultHost.Content = BuildFocusedView(active, fontSize);
        }
    }

    private UIElement BuildFocusedView(ServiceResult result, double fontSize)
    {
        var stack = new StackPanel { Margin = new Thickness(16, 14, 16, 14) };

        if (result.Error is not null)
        {
            stack.Children.Add(BuildErrorBanner(result.Error, () => ViewModel.Run(result), compact: false));
            return stack;
        }

        if (!string.IsNullOrEmpty(result.Reasoning))
        {
            stack.Children.Add(BuildReasoningExpander(result.Reasoning, result.Loading && string.IsNullOrEmpty(result.Text), compact: false));
        }

        if (string.IsNullOrEmpty(result.Text))
        {
            if (result.Loading && string.IsNullOrEmpty(result.Reasoning))
            {
                stack.Children.Add(BuildShimmerPlaceholder());
            }
            else if (!result.Started)
            {
                if (ViewModel.LastRequest is not null)
                {
                    var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 4, 0, 4) };
                    row.Children.Add(new TextBlock
                    {
                        Text = "按需服务尚未请求",
                        FontSize = 12.5,
                        Foreground = ThemePalette.SecondaryText,
                        VerticalAlignment = VerticalAlignment.Center,
                        Margin = new Thickness(0, 0, 10, 0)
                    });
                    row.Children.Add(UiControls.PillButton("✦ 立即请求", () => ViewModel.Run(result), prominent: true));
                    stack.Children.Add(row);
                }
                else
                {
                    stack.Children.Add(new TextBlock
                    {
                        Text = "输入或划词后，译文将在此处呈现",
                        FontSize = 13,
                        Foreground = ThemePalette.TertiaryText,
                        Margin = new Thickness(0, 4, 0, 4)
                    });
                }
            }
        }
        else
        {
            var isHero = result.Text.Length <= 48 &&
                         !result.Text.Contains('\n') &&
                         !result.Text.Contains('#') &&
                         !result.Text.Contains("- ");
            var renderSize = isHero ? Math.Max(fontSize + 5, 19) : fontSize + 0.5;
            var weight = isHero ? FontWeights.Medium : FontWeights.Regular;
            stack.Children.Add(BuildSelectableRichText(result.Text, result.Config.Type.IsAI(), renderSize, weight, result.Loading));
        }

        return stack;
    }

    private UIElement BuildSplitCompareView(double fontSize)
    {
        var outer = new StackPanel { Margin = new Thickness(12, 10, 12, 12) };
        var activePairs = ViewModel.Results
            .Select((r, i) => (Index: i, Result: r))
            .Where(x => !x.Result.Config.ManualTrigger || x.Result.Started)
            .ToList();
        var unstartedManual = ViewModel.Results
            .Where(r => r.Config.ManualTrigger && !r.Started)
            .ToList();

        var cardWidth = Width - _insets.Horizontal * 2;
        var twoCols = cardWidth >= 460 && activePairs.Count >= 2;

        if (twoCols)
        {
            var grid = new UniformGrid { Columns = 2 };
            foreach (var (index, item) in activePairs)
            {
                var card = BuildSplitCard(item, index, fontSize);
                card.Margin = new Thickness(4);
                grid.Children.Add(card);
            }
            outer.Children.Add(grid);
        }
        else
        {
            foreach (var (index, item) in activePairs)
            {
                var card = BuildSplitCard(item, index, fontSize);
                card.Margin = new Thickness(2, 4, 2, 4);
                outer.Children.Add(card);
            }
        }

        if (unstartedManual.Count > 0)
        {
            var chips = new WrapPanel { Margin = new Thickness(4, 8, 4, 0) };
            foreach (var m in unstartedManual)
            {
                var captured = m;
                var chip = UiControls.PillButton($"✦ {captured.Config.Name}", () => ViewModel.Run(captured), $"点击请求「{captured.Config.Name}」");
                chip.Margin = new Thickness(0, 0, 6, 4);
                chips.Children.Add(chip);
            }
            outer.Children.Add(chips);
        }

        return outer;
    }

    private Border BuildSplitCard(ServiceResult result, int index, double fontSize)
    {
        var body = new StackPanel();
        var header = new Grid { Margin = new Thickness(0, 0, 0, 7) };
        header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var dot = UiControls.ServiceDot(result.Config.Type, 7.5);
        dot.Margin = new Thickness(0, 0, 6, 0);
        var title = new TextBlock
        {
            Text = result.Loading ? $"{result.Config.Name} …" : result.Config.Name,
            FontSize = 11.5,
            FontWeight = FontWeights.SemiBold,
            Foreground = ThemePalette.SecondaryText,
            VerticalAlignment = VerticalAlignment.Center,
            TextTrimming = TextTrimming.CharacterEllipsis
        };

        var actions = new StackPanel { Orientation = Orientation.Horizontal, Opacity = 0.0 };
        if (!string.IsNullOrEmpty(result.Text))
        {
            actions.Children.Add(UiControls.IconButton("🔊", () =>
                Speaker.Shared.Toggle(result.Text, ViewModel.LastRequest?.To ?? Coc.Core.Languages.Language.En, result.Id.ToString()), "朗读", size: 22, fontSize: 10.5));
            actions.Children.Add(UiControls.IconButton("⧉", () => ViewModel.CopyResult(index), $"复制（Ctrl+{index + 1}）", size: 22, fontSize: 11));
        }
        if (result.Started && !result.Loading)
        {
            actions.Children.Add(UiControls.IconButton("↻", () => ViewModel.Run(result), "重试", size: 22, fontSize: 11));
        }
        actions.Children.Add(UiControls.IconButton("⤢", () =>
        {
            AppSettings.Shared.Data.SplitCompareMode = false;
            AppSettings.Shared.NotifyChanged();
            ViewModel.SelectService(result);
        }, "聚焦查看", size: 22, fontSize: 10.5));

        Grid.SetColumn(dot, 0);
        Grid.SetColumn(title, 1);
        Grid.SetColumn(actions, 2);
        header.Children.Add(dot);
        header.Children.Add(title);
        header.Children.Add(actions);
        body.Children.Add(header);

        if (result.Error is not null)
        {
            body.Children.Add(BuildErrorBanner(result.Error, () => ViewModel.Run(result), compact: true));
        }
        else
        {
            if (!string.IsNullOrEmpty(result.Reasoning))
            {
                body.Children.Add(BuildReasoningExpander(result.Reasoning, string.IsNullOrEmpty(result.Text), compact: true));
            }
            if (string.IsNullOrEmpty(result.Text))
            {
                if (result.Loading && string.IsNullOrEmpty(result.Reasoning))
                    body.Children.Add(BuildShimmerPlaceholder());
                else if (!result.Started)
                    body.Children.Add(new TextBlock { Text = "回车开始翻译", FontSize = 12, Foreground = ThemePalette.TertiaryText });
            }
            else
            {
                body.Children.Add(BuildSelectableRichText(result.Text, result.Config.Type.IsAI(), fontSize, FontWeights.Regular, result.Loading));
            }
        }

        var card = new Border
        {
            CornerRadius = new CornerRadius(13),
            Padding = new Thickness(12, 10, 12, 11),
            Background = ThemePalette.SubtleFill,
            BorderBrush = result.Error is not null
                ? new SolidColorBrush(Color.FromArgb(0x55, 0xEF, 0x44, 0x44))
                : ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.9),
            Child = body
        };
        card.MouseEnter += (_, _) => actions.Opacity = 1.0;
        card.MouseLeave += (_, _) => actions.Opacity = 0.0;
        card.MouseLeftButtonDown += (_, e) =>
        {
            if (e.ClickCount == 2)
            {
                AppSettings.Shared.Data.SplitCompareMode = false;
                AppSettings.Shared.NotifyChanged();
                ViewModel.SelectService(result);
            }
        };
        return card;
    }

    private RichTextBox BuildSelectableRichText(string text, bool markdown, double fontSize, FontWeight weight, bool streaming)
    {
        var rtb = new RichTextBox
        {
            IsReadOnly = true,
            IsDocumentEnabled = true,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Margin = new Thickness(0),
            VerticalScrollBarVisibility = ScrollBarVisibility.Disabled,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Document = MarkdownRenderer.BuildDocument(
                text,
                markdown,
                fontSize,
                weight,
                ThemePalette.PrimaryText,
                ThemePalette.AccentBrush,
                ThemePalette.CodeBackground,
                streaming)
        };
        rtb.GotFocus += (_, _) => _lastFocusedResultBox = rtb;
        rtb.SelectionChanged += (_, _) => { if (!rtb.Selection.IsEmpty) _lastFocusedResultBox = rtb; };
        return rtb;
    }

    private static Expander BuildReasoningExpander(string reasoning, bool isThinking, bool compact)
    {
        return new Expander
        {
            Header = new TextBlock
            {
                Text = isThinking ? (compact ? "💭 思考中…" : "💭 正在思考…") : "💭 思考过程",
                FontSize = compact ? 11 : 11.5,
                FontWeight = FontWeights.Medium,
                Foreground = ThemePalette.SecondaryText
            },
            Margin = new Thickness(0, 0, 0, 8),
            Padding = new Thickness(compact ? 4 : 8, 4, compact ? 4 : 8, 6),
            Background = ThemePalette.SubtleFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(compact ? 0 : 0.75),
            Content = new TextBox
            {
                Text = reasoning,
                IsReadOnly = true,
                TextWrapping = TextWrapping.Wrap,
                Background = Brushes.Transparent,
                BorderThickness = new Thickness(0),
                FontSize = compact ? 11 : 11.5,
                Foreground = ThemePalette.SecondaryText,
                Margin = new Thickness(2, 4, 2, 0)
            }
        };
    }

    private static Border BuildErrorBanner(string error, Action onRetry, bool compact)
    {
        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var msg = new TextBox
        {
            Text = "⚠ " + error,
            IsReadOnly = true,
            TextWrapping = TextWrapping.Wrap,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            FontSize = compact ? 11.5 : 12.5,
            Foreground = ThemePalette.DangerBrush,
            Margin = new Thickness(0, 0, 8, 0)
        };
        var retry = UiControls.PillButton("重试", onRetry, destructive: true, padding: new Thickness(9, 3.5, 9, 3.5), cornerRadius: 10);
        retry.VerticalAlignment = VerticalAlignment.Top;

        Grid.SetColumn(msg, 0);
        Grid.SetColumn(retry, 1);
        grid.Children.Add(msg);
        grid.Children.Add(retry);

        return new Border
        {
            CornerRadius = new CornerRadius(11),
            Padding = new Thickness(compact ? 8 : 11),
            Background = new SolidColorBrush(Color.FromArgb(0x16, 0xEF, 0x44, 0x44)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(0x40, 0xEF, 0x44, 0x44)),
            BorderThickness = new Thickness(0.8),
            Child = grid
        };
    }

    private static StackPanel BuildShimmerPlaceholder()
    {
        var panel = new StackPanel { Margin = new Thickness(0, 4, 0, 4) };
        var bar1 = new Border { Height = 12, CornerRadius = new CornerRadius(6), Background = ThemePalette.HoverFill, Margin = new Thickness(0, 0, 40, 8) };
        var bar2 = new Border { Height = 12, CornerRadius = new CornerRadius(6), Background = ThemePalette.SubtleFill, Margin = new Thickness(0, 0, 120, 0) };

        var anim = new DoubleAnimation(0.35, 0.9, TimeSpan.FromMilliseconds(750))
        {
            AutoReverse = true,
            RepeatBehavior = RepeatBehavior.Forever
        };
        bar1.BeginAnimation(OpacityProperty, anim);
        bar2.BeginAnimation(OpacityProperty, anim);

        panel.Children.Add(bar1);
        panel.Children.Add(bar2);
        return panel;
    }

    private void RefreshFooter()
    {
        var active = ViewModel.ActiveResult;
        var activeIdx = ViewModel.ActiveResultIndex ?? 0;
        var hasResultText = active is not null && !string.IsNullOrEmpty(active.Text);
        var speakId = hasResultText ? active!.Id.ToString() : "source";
        var isSpeaking = Speaker.Shared.SpeakingId == speakId;

        if (_speakBtn.Content is Border spB && spB.Child is TextBlock spT)
        {
            spT.Text = isSpeaking ? "■ 停止" : "🔊 朗读";
            spT.Foreground = isSpeaking ? ThemePalette.AccentBrush : ThemePalette.PrimaryText;
        }

        if (_copyBtn.Content is Border cpB)
        {
            var stack = new StackPanel { Orientation = Orientation.Horizontal };
            stack.Children.Add(new TextBlock
            {
                Text = _copiedFeedback ? "✓ 已复制" : "⧉ 复制",
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = _copiedFeedback ? ThemePalette.SuccessBrush : ThemePalette.PrimaryText,
                VerticalAlignment = VerticalAlignment.Center
            });
            if (!_copiedFeedback && activeIdx < 9)
            {
                var kc = UiControls.GlassKeycap($"Ctrl+{activeIdx + 1}");
                kc.Margin = new Thickness(6, 0, 0, 0);
                stack.Children.Add(kc);
            }
            cpB.Child = stack;
        }

        if (_retryBtn.Content is Border rtB)
        {
            var stack = new StackPanel { Orientation = Orientation.Horizontal };
            stack.Children.Add(new TextBlock
            {
                Text = "↻ 重试",
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = ThemePalette.PrimaryText,
                VerticalAlignment = VerticalAlignment.Center
            });
            var kc = UiControls.GlassKeycap("Ctrl+R");
            kc.Margin = new Thickness(6, 0, 0, 0);
            stack.Children.Add(kc);
            rtB.Child = stack;
        }
    }

    private void SpeakCurrent()
    {
        var active = ViewModel.ActiveResult;
        if (active is not null && !string.IsNullOrWhiteSpace(active.Text))
        {
            Speaker.Shared.Toggle(active.Text, ViewModel.LastRequest?.To ?? Coc.Core.Languages.Language.En, active.Id.ToString());
        }
        else if (!string.IsNullOrWhiteSpace(ViewModel.Input))
        {
            Speaker.Shared.Toggle(ViewModel.Input, ViewModel.Detected ?? LanguageDetector.Detect(ViewModel.Input), "source");
        }
    }

    private void CopyCurrentResult()
    {
        var target = ViewModel.ActiveResult;
        if (target is null || string.IsNullOrEmpty(target.Text))
        {
            target = ViewModel.Results.FirstOrDefault(r => !string.IsNullOrEmpty(r.Text));
        }
        if (target is null) return;

        ClipboardService.Copy(target.Text);
        _copiedFeedback = true;
        RefreshFooter();
        _copiedResetTimer.Stop();
        _copiedResetTimer.Start();
    }

    private void RetryCurrent()
    {
        if (AppSettings.Shared.Data.SplitCompareMode)
        {
            ViewModel.RetryAll();
        }
        else if (ViewModel.LastRequest is not null && ViewModel.ActiveResult is ServiceResult active)
        {
            ViewModel.Run(active);
        }
        else
        {
            ViewModel.Translate();
        }
    }

    private void OnResizeGripDown(object sender, MouseButtonEventArgs e)
    {
        _isResizingWidth = true;
        NativeMethods.GetCursorPos(out var pt);
        _resizeStartScreen = new Point(pt.X, pt.Y);
        _resizeStartWidth = Width;
        ((UIElement)sender).CaptureMouse();
        e.Handled = true;
    }

    private void OnResizeGripMove(object sender, System.Windows.Input.MouseEventArgs e)
    {
        if (!_isResizingWidth) return;
        NativeMethods.GetCursorPos(out var pt);
        var source = PresentationSource.FromVisual(this);
        var dpiX = source?.CompositionTarget?.TransformToDevice.M11 ?? 1.0;
        var dx = (pt.X - _resizeStartScreen.X) / dpiX;
        var minPanel = PanelGeometry.MinPanelSize(_insets).Width;
        var maxPanel = 900 + _insets.Horizontal * 2;
        Width = Math.Clamp(_resizeStartWidth + dx, minPanel, maxPanel);
    }

    private void OnResizeGripUp(object sender, MouseButtonEventArgs e)
    {
        if (!_isResizingWidth) return;
        _isResizingWidth = false;
        ((UIElement)sender).ReleaseMouseCapture();
        AppSettings.Shared.Data.WindowWidth = Math.Round(PanelGeometry.CardWidth(Width, _insets));
        AppSettings.Shared.NotifyChanged();
        ScheduleHeightSync();
    }

    private static double GetSystemDpiScale()
    {
        using var g = System.Drawing.Graphics.FromHwnd(IntPtr.Zero);
        return g.DpiX / 96.0;
    }
}
