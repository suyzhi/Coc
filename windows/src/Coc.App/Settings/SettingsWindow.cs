using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using Coc.App.AppShell;
using Coc.App.Components;
using Coc.App.Theme;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Core.Text;
using Coc.Services;
using Coc.Platform.Capture;
using Coc.Platform.Hotkey;
using Coc.Platform.System;
using Microsoft.Win32;
using Brushes = System.Windows.Media.Brushes;
using Button = System.Windows.Controls.Button;
using Color = System.Windows.Media.Color;
using ComboBox = System.Windows.Controls.ComboBox;
using ContextMenu = System.Windows.Controls.ContextMenu;
using Cursors = System.Windows.Input.Cursors;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using MenuItem = System.Windows.Controls.MenuItem;
using MessageBox = System.Windows.MessageBox;
using Orientation = System.Windows.Controls.Orientation;

namespace Coc.App.Settings;

/// <summary>现代双栏侧边栏偏好设置窗口（通用 / 翻译服务 / 快捷键 / 高级）。</summary>
public sealed class SettingsWindow : Window
{
    private readonly Action _onOpenHistory;
    private readonly Action _onOpenWelcome;
    private SettingsTab _selectedTab = SettingsTab.General;
    private Guid? _selectedServiceId;

    private readonly StackPanel _navList;
    private readonly TextBlock _historyCountBadge;
    private readonly ContentControl _detailHost;

    public SettingsWindow(Action onOpenHistory, Action onOpenWelcome)
    {
        _onOpenHistory = onOpenHistory;
        _onOpenWelcome = onOpenWelcome;

        Title = "Coc 偏好设置";
        Icon = AppIconFactory.CreateImageSource(64);
        Width = 880;
        Height = 640;
        MinWidth = 760;
        MinHeight = 540;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = ThemePalette.WindowBackground;

        SourceInitialized += (_, _) => WindowsTheme.ApplyStandardChrome(this);

        // 左侧导航栏
        var logoImg = new Image
        {
            Source = AppIconFactory.CreateImageSource(64),
            Width = 30,
            Height = 30,
            VerticalAlignment = VerticalAlignment.Center
        };
        var brandText = new StackPanel { Margin = new Thickness(10, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
        brandText.Children.Add(new TextBlock
        {
            Text = "Coc 翻译",
            FontSize = 14.5,
            FontWeight = FontWeights.Bold,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText
        });
        brandText.Children.Add(new TextBlock
        {
            Text = "Windows 原生版",
            FontSize = 10.5,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.SecondaryText
        });

        var brandHeader = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Margin = new Thickness(16, 20, 14, 18),
            Children = { logoImg, brandText }
        };

        _navList = new StackPanel { Margin = new Thickness(10, 0, 10, 0) };

        _historyCountBadge = new TextBlock
        {
            FontSize = 10.5,
            FontWeight = FontWeights.SemiBold,
            Foreground = ThemePalette.SecondaryText,
            VerticalAlignment = VerticalAlignment.Center
        };
        var historyFooterBtn = BuildSidebarFooterButton();

        var sidebarGrid = new Grid();
        sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        Grid.SetRow(brandHeader, 0);
        Grid.SetRow(_navList, 1);
        Grid.SetRow(historyFooterBtn, 2);
        sidebarGrid.Children.Add(brandHeader);
        sidebarGrid.Children.Add(_navList);
        sidebarGrid.Children.Add(historyFooterBtn);

        var sidebar = new Border
        {
            Width = 206,
            Background = ThemePalette.SidebarBackground,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0, 0, 1, 0),
            Child = sidebarGrid
        };

        _detailHost = new ContentControl { Background = ThemePalette.WindowBackground };

        var root = new Grid();
        root.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        Grid.SetColumn(sidebar, 0);
        Grid.SetColumn(_detailHost, 1);
        root.Children.Add(sidebar);
        root.Children.Add(_detailHost);
        Content = root;

        HistoryStore.Shared.Changed += () => Dispatcher.BeginInvoke(RefreshSidebar);
        AppSettings.Shared.ServicesChanged += () => Dispatcher.BeginInvoke(RefreshSidebar);

        SelectTab(SettingsTab.General);
    }

    public void SelectTab(SettingsTab tab)
    {
        _selectedTab = tab;
        RefreshSidebar();
        RenderCurrentTab();
    }

    public void SelectServiceByIndex(int index)
    {
        var services = AppSettings.Shared.Data.Services;
        if (index >= 0 && index < services.Count)
        {
            _selectedServiceId = services[index].Id;
            if (_selectedTab == SettingsTab.Services) RenderCurrentTab();
        }
    }

    private UIElement BuildSidebarFooterButton()
    {
        var wrap = new StackPanel { Margin = new Thickness(10, 0, 10, 12) };
        var div = UiControls.OpticalHairline();
        div.Margin = new Thickness(4, 0, 4, 10);
        wrap.Children.Add(div);

        var row = new Grid();
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var icon = UiControls.ActionIconBadge("◷", ThemePalette.AccentColor, 24);
        var label = new TextBlock
        {
            Text = "历史与收藏",
            FontSize = 12.5,
            FontWeight = FontWeights.Medium,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(9, 0, 0, 0)
        };
        var badge = new Border
        {
            CornerRadius = new CornerRadius(8),
            Padding = new Thickness(6, 1.5, 6, 1.5),
            Background = ThemePalette.SubtleFill,
            Child = _historyCountBadge
        };
        Grid.SetColumn(icon, 0);
        Grid.SetColumn(label, 1);
        Grid.SetColumn(badge, 2);
        row.Children.Add(icon);
        row.Children.Add(label);
        row.Children.Add(badge);

        var btnBorder = new Border
        {
            CornerRadius = new CornerRadius(10),
            Padding = new Thickness(8, 7, 10, 7),
            Background = Brushes.Transparent,
            Child = row
        };
        var btn = new Button
        {
            Content = btnBorder,
            Cursor = Cursors.Hand,
            Template = UiControls.CreatePlainButtonTemplate()
        };
        btn.MouseEnter += (_, _) => btnBorder.Background = ThemePalette.HoverFill;
        btn.MouseLeave += (_, _) => btnBorder.Background = Brushes.Transparent;
        btn.Click += (_, _) => _onOpenHistory();
        wrap.Children.Add(btn);
        return wrap;
    }

    private void RefreshSidebar()
    {
        _historyCountBadge.Text = HistoryStore.Shared.Items.Count.ToString();
        _navList.Children.Clear();

        var tabs = new (SettingsTab Tab, string Title, string Glyph, Color Tint)[]
        {
            (SettingsTab.General, "通用", "⚙", Color.FromRgb(0x40, 0x8C, 0xFA)),
            (SettingsTab.Services, "翻译服务", "✦", Color.FromRgb(0x8A, 0x5C, 0xF5)),
            (SettingsTab.Shortcuts, "快捷键", "⌘", Color.FromRgb(0xF2, 0x85, 0x33)),
            (SettingsTab.Advanced, "高级", "☰", Color.FromRgb(0x38, 0xB8, 0x8F))
        };

        foreach (var (tab, title, glyph, tint) in tabs)
        {
            var selected = _selectedTab == tab;
            var row = new Grid();
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var iconBg = new Border
            {
                Width = 24,
                Height = 24,
                CornerRadius = new CornerRadius(7),
                Background = selected
                    ? new SolidColorBrush(tint)
                    : new SolidColorBrush(Color.FromArgb(0x28, tint.R, tint.G, tint.B)),
                Child = new TextBlock
                {
                    Text = glyph,
                    FontSize = 12,
                    FontWeight = FontWeights.Bold,
                    Foreground = selected ? Brushes.White : new SolidColorBrush(tint),
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center
                }
            };

            var label = new TextBlock
            {
                Text = title,
                FontSize = 13,
                FontWeight = selected ? FontWeights.SemiBold : FontWeights.Medium,
                FontFamily = UiControls.UiFont,
                Foreground = selected ? ThemePalette.PrimaryText : ThemePalette.SecondaryText,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(10, 0, 0, 0)
            };

            Grid.SetColumn(iconBg, 0);
            Grid.SetColumn(label, 1);
            row.Children.Add(iconBg);
            row.Children.Add(label);

            if (tab == SettingsTab.Services)
            {
                var countBadge = new Border
                {
                    CornerRadius = new CornerRadius(8),
                    Padding = new Thickness(6.5, 1.5, 6.5, 1.5),
                    Background = ThemePalette.SubtleFill,
                    Child = new TextBlock
                    {
                        Text = AppSettings.Shared.EnabledServices.Count.ToString(),
                        FontSize = 10.5,
                        FontWeight = FontWeights.SemiBold,
                        Foreground = ThemePalette.SecondaryText
                    }
                };
                Grid.SetColumn(countBadge, 2);
                row.Children.Add(countBadge);
            }
            else if (tab == SettingsTab.Shortcuts && HotkeyManager.Shared.Failures.Count > 0)
            {
                var dot = new Border
                {
                    Width = 8,
                    Height = 8,
                    CornerRadius = new CornerRadius(4),
                    Background = ThemePalette.WarningBrush,
                    VerticalAlignment = VerticalAlignment.Center
                };
                Grid.SetColumn(dot, 2);
                row.Children.Add(dot);
            }

            var itemBorder = new Border
            {
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(10, 7.5, 10, 7.5),
                Margin = new Thickness(0, 0, 0, 4),
                Background = selected ? ThemePalette.ActivePillFill : Brushes.Transparent,
                BorderBrush = selected ? ThemePalette.CardBorder : Brushes.Transparent,
                BorderThickness = new Thickness(0.8),
                Child = row
            };

            var captured = tab;
            var btn = new Button
            {
                Content = itemBorder,
                Cursor = Cursors.Hand,
                Template = UiControls.CreatePlainButtonTemplate()
            };
            btn.MouseEnter += (_, _) => { if (!selected) itemBorder.Background = ThemePalette.SubtleFill; };
            btn.MouseLeave += (_, _) => { if (!selected) itemBorder.Background = Brushes.Transparent; };
            btn.Click += (_, _) => SelectTab(captured);
            _navList.Children.Add(btn);
        }
    }

    private void RenderCurrentTab()
    {
        _detailHost.Content = _selectedTab switch
        {
            SettingsTab.General => BuildGeneralPage(),
            SettingsTab.Services => BuildServicesPage(),
            SettingsTab.Shortcuts => BuildShortcutsPage(),
            SettingsTab.Advanced => BuildAdvancedPage(),
            _ => BuildGeneralPage()
        };
    }

    // ==================== 1. 通用 ====================

    private UIElement BuildGeneralPage()
    {
        var s = AppSettings.Shared.Data;
        var page = new StackPanel { Margin = new Thickness(26, 24, 26, 28) };
        page.Children.Add(UiControls.SettingsPageHeader("通用", "配置启动行为、默认互译语言与主翻译浮窗体验"));

        // 启动与托盘
        var startupPanel = new StackPanel();
        var loginErrorText = new TextBlock
        {
            FontSize = 11.5,
            Foreground = ThemePalette.DangerBrush,
            Margin = new Thickness(14, 0, 14, 8),
            Visibility = Visibility.Collapsed
        };
        var loginSwitch = UiControls.ToggleSwitch(LaunchAtLogin.IsEnabled, on =>
        {
            try
            {
                LaunchAtLogin.SetEnabled(on);
                loginErrorText.Visibility = Visibility.Collapsed;
            }
            catch (Exception ex)
            {
                loginErrorText.Text = ex.Message;
                loginErrorText.Visibility = Visibility.Visible;
            }
        });
        startupPanel.Children.Add(UiControls.SettingsRow(
            "开机自动启动",
            loginSwitch,
            "登录 Windows 后静默常驻系统托盘，随时呼出翻译",
            UiControls.ActionIconBadge("▶", Color.FromRgb(0x22, 0xC5, 0x5E))));
        startupPanel.Children.Add(loginErrorText);
        startupPanel.Children.Add(UiControls.OpticalHairline());
        startupPanel.Children.Add(UiControls.SettingsRow(
            "左键点击托盘图标打开输入翻译",
            UiControls.ToggleSwitch(s.StatusClickOpensInput, v => { s.StatusClickOpensInput = v; AppSettings.Shared.NotifyChanged(); }),
            "右键点击托盘图标显示完整功能菜单",
            UiControls.ActionIconBadge("▢", Color.FromRgb(0x3B, 0x82, 0xF6))));
        page.Children.Add(UiControls.SettingsCard("启动与系统托盘", startupPanel));

        // 自动互译语言
        var langPanel = new StackPanel();
        langPanel.Children.Add(UiControls.SettingsRow(
            "首选语言",
            MakeLanguageCombo(s.PrimaryLanguage, l => { s.PrimaryLanguage = l; AppSettings.Shared.NotifyChanged(); }),
            leading: UiControls.ActionIconBadge("文", Color.FromRgb(0x63, 0x66, 0xF1))));
        langPanel.Children.Add(UiControls.OpticalHairline());
        langPanel.Children.Add(UiControls.SettingsRow(
            "次选语言",
            MakeLanguageCombo(s.SecondaryLanguage, l => { s.SecondaryLanguage = l; AppSettings.Shared.NotifyChanged(); }),
            leading: UiControls.ActionIconBadge("A", Color.FromRgb(0x14, 0xB8, 0xA6))));
        page.Children.Add(UiControls.SettingsCard(
            "自动互译语言",
            langPanel,
            "目标语言设为「自动」时：原文为首选语言则译为次选语言，否则译为首选语言。"));

        // 翻译浮窗
        var winPanel = new StackPanel();
        var layoutCombo = new ComboBox { Width = 150 };
        layoutCombo.Items.Add("单栏聚焦");
        layoutCombo.Items.Add("分栏对比");
        layoutCombo.SelectedIndex = s.SplitCompareMode ? 1 : 0;
        layoutCombo.SelectionChanged += (_, _) =>
        {
            s.SplitCompareMode = layoutCombo.SelectedIndex == 1;
            AppSettings.Shared.NotifyChanged();
        };
        winPanel.Children.Add(UiControls.SettingsRow("默认视图布局", layoutCombo, "也可在浮窗内按 Ctrl+\\ 随时切换"));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("划词 / 截图弹出位置", MakePositionCombo(s.WindowPosition, p => { s.WindowPosition = p; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("输入翻译弹出位置", MakePositionCombo(s.InputWindowPosition, p => { s.InputWindowPosition = p; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("浮窗宽度", MakeSliderWithBadge(s.WindowWidth, 380, 900, 10, "px", v => { s.WindowWidth = v; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("最大高度", MakeSliderWithBadge(s.MaxWindowHeight, 300, 1200, 20, "px", v => { s.MaxWindowHeight = v; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("译文字号", MakeSliderWithBadge(s.FontSize, 11, 24, 1, "pt", v => { s.FontSize = v; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("失去焦点时自动关闭", UiControls.ToggleSwitch(s.CloseOnDeactivate, v => { s.CloseOnDeactivate = v; AppSettings.Shared.NotifyChanged(); }), "点击外部区域收起浮窗（钉住的窗口除外）"));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("翻译完成后自动复制第一个结果", UiControls.ToggleSwitch(s.AutoCopyFirstResult, v => { s.AutoCopyFirstResult = v; AppSettings.Shared.NotifyChanged(); })));
        winPanel.Children.Add(UiControls.OpticalHairline());
        winPanel.Children.Add(UiControls.SettingsRow("重新打开输入翻译时保留上次内容", UiControls.ToggleSwitch(s.KeepInputOnReopen, v => { s.KeepInputOnReopen = v; AppSettings.Shared.NotifyChanged(); })));
        page.Children.Add(UiControls.SettingsCard("翻译浮窗", winPanel));

        return new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = page };
    }

    // ==================== 2. 翻译服务 ====================

    private UIElement BuildServicesPage()
    {
        var services = AppSettings.Shared.Data.Services;
        if (_selectedServiceId is null || !services.Any(x => x.Id == _selectedServiceId.Value))
        {
            _selectedServiceId = services.FirstOrDefault()?.Id;
        }

        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(240) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        // 左栏：服务列表 + 添加菜单
        var leftGrid = new Grid();
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var leftHeader = new Grid { Margin = new Thickness(14, 20, 14, 12) };
        leftHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        leftHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var headerTitle = new StackPanel();
        headerTitle.Children.Add(new TextBlock { Text = "翻译服务", FontSize = 15, FontWeight = FontWeights.Bold, Foreground = ThemePalette.PrimaryText });
        headerTitle.Children.Add(new TextBlock
        {
            Text = $"{AppSettings.Shared.EnabledServices.Count} / {services.Count} 已启用",
            FontSize = 11,
            Foreground = ThemePalette.SecondaryText,
            Margin = new Thickness(0, 2, 0, 0)
        });

        Button? addBtnRef = null;
        addBtnRef = UiControls.PillButton("+ 添加", () => OpenAddServiceMenu(addBtnRef!), "添加翻译或 AI 服务", prominent: true, padding: new Thickness(10, 4.5, 10, 4.5));
        Grid.SetColumn(headerTitle, 0);
        Grid.SetColumn(addBtnRef, 1);
        leftHeader.Children.Add(headerTitle);
        leftHeader.Children.Add(addBtnRef);

        var listStack = new StackPanel { Margin = new Thickness(8, 6, 8, 6) };
        for (var i = 0; i < services.Count; i++)
        {
            var idx = i;
            var svc = services[i];
            var isSelected = _selectedServiceId == svc.Id;

            var row = new Grid();
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var badge = UiControls.ServiceBadge(svc.Type, 26);
            badge.Opacity = svc.Enabled ? 1.0 : 0.42;

            var info = new StackPanel { Margin = new Thickness(9, 0, 6, 0), VerticalAlignment = VerticalAlignment.Center };
            info.Children.Add(new TextBlock
            {
                Text = svc.Name,
                FontSize = 12.5,
                FontWeight = isSelected ? FontWeights.SemiBold : FontWeights.Medium,
                Foreground = svc.Enabled ? ThemePalette.PrimaryText : ThemePalette.SecondaryText,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            info.Children.Add(new TextBlock
            {
                Text = ServiceSubtitle(svc),
                FontSize = 10.5,
                Foreground = ThemePalette.TertiaryText,
                TextTrimming = TextTrimming.CharacterEllipsis
            });

            var sw = UiControls.ToggleSwitch(svc.Enabled, v =>
            {
                svc.Enabled = v;
                AppSettings.Shared.NotifyChanged(servicesChanged: true);
                RenderCurrentTab();
            });

            Grid.SetColumn(badge, 0);
            Grid.SetColumn(info, 1);
            Grid.SetColumn(sw, 2);
            row.Children.Add(badge);
            row.Children.Add(info);
            row.Children.Add(sw);

            var card = new Border
            {
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(9, 7.5, 9, 7.5),
                Margin = new Thickness(0, 0, 0, 4),
                Cursor = Cursors.Hand,
                Background = isSelected ? ThemePalette.ActivePillFill : Brushes.Transparent,
                BorderBrush = isSelected ? ThemePalette.AccentBrush : Brushes.Transparent,
                BorderThickness = new Thickness(0.8),
                Child = row
            };

            var menu = new ContextMenu();
            if (idx > 0)
            {
                var up = new MenuItem { Header = "上移" };
                up.Click += (_, _) => MoveService(idx, idx - 1);
                menu.Items.Add(up);
            }
            if (idx < services.Count - 1)
            {
                var down = new MenuItem { Header = "下移" };
                down.Click += (_, _) => MoveService(idx, idx + 1);
                menu.Items.Add(down);
            }
            var dup = new MenuItem { Header = "复制一份" };
            dup.Click += (_, _) => DuplicateService(svc.Id);
            menu.Items.Add(dup);
            menu.Items.Add(new Separator());
            var del = new MenuItem { Header = "删除" };
            del.Click += (_, _) => RemoveService(svc.Id);
            menu.Items.Add(del);
            card.ContextMenu = menu;

            card.MouseLeftButtonDown += (_, _) =>
            {
                _selectedServiceId = svc.Id;
                RenderCurrentTab();
            };

            listStack.Children.Add(card);
        }

        var footerTip = new TextBlock
        {
            Text = "右键服务项可排序、复制或删除",
            FontSize = 10.5,
            Foreground = ThemePalette.TertiaryText,
            Margin = new Thickness(14, 8, 14, 10)
        };

        Grid.SetRow(leftHeader, 0);
        Grid.SetRow(UiControls.OpticalHairline(), 1);
        var listScroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = listStack };
        Grid.SetRow(listScroll, 2);
        Grid.SetRow(footerTip, 3);
        leftGrid.Children.Add(leftHeader);
        leftGrid.Children.Add(listScroll);
        leftGrid.Children.Add(footerTip);

        var leftCol = new Border
        {
            Background = ThemePalette.SubtleFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0, 0, 1, 0),
            Child = leftGrid
        };

        // 右栏：服务编辑器
        UIElement rightCol;
        var selectedSvc = services.FirstOrDefault(x => x.Id == _selectedServiceId);
        if (selectedSvc is not null)
        {
            rightCol = BuildServiceEditor(selectedSvc);
        }
        else
        {
            rightCol = new TextBlock
            {
                Text = "选择左侧的服务进行配置",
                FontSize = 13,
                Foreground = ThemePalette.SecondaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }

        Grid.SetColumn(leftCol, 0);
        Grid.SetColumn(rightCol, 1);
        grid.Children.Add(leftCol);
        grid.Children.Add(rightCol);
        return grid;
    }

    private UIElement BuildServiceEditor(ServiceConfig cfg)
    {
        var page = new StackPanel { Margin = new Thickness(22, 22, 22, 26) };

        // 头部卡片：图标、可编辑名称、测试按钮、启用开关
        var headerStack = new StackPanel { Margin = new Thickness(14) };
        var topRow = new Grid();
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        topRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var badge = UiControls.ServiceBadge(cfg.Type, 40);
        var nameCol = new StackPanel { Margin = new Thickness(12, 0, 10, 0), VerticalAlignment = VerticalAlignment.Center };
        var nameBox = new TextBox
        {
            Text = cfg.Name,
            FontSize = 16.5,
            FontWeight = FontWeights.Bold,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText,
            CaretBrush = ThemePalette.AccentBrush,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0)
        };
        nameBox.TextChanged += (_, _) =>
        {
            cfg.Name = nameBox.Text;
            AppSettings.Shared.NotifyChanged(servicesChanged: true);
        };
        nameCol.Children.Add(nameBox);
        nameCol.Children.Add(new TextBlock
        {
            Text = cfg.Type.Title(),
            FontSize = 11.5,
            Foreground = ThemePalette.SecondaryText,
            Margin = new Thickness(2, 1, 0, 0)
        });

        var testBanner = new Border
        {
            Visibility = Visibility.Collapsed,
            CornerRadius = new CornerRadius(9),
            Padding = new Thickness(10, 8, 10, 8),
            Margin = new Thickness(0, 10, 0, 0),
            BorderThickness = new Thickness(0.8)
        };
        var testBannerText = new TextBox
        {
            IsReadOnly = true,
            TextWrapping = TextWrapping.Wrap,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            FontSize = 12
        };
        testBanner.Child = testBannerText;

        Button? testBtnRef = null;
        testBtnRef = UiControls.PillButton("⚡ 测试", () => _ = RunServiceTestAsync(cfg, testBtnRef!, testBanner, testBannerText), "发送示例文本测试连通性", padding: new Thickness(12, 5.5, 12, 5.5));
        testBtnRef.Margin = new Thickness(0, 0, 10, 0);

        var enabledSwitch = UiControls.ToggleSwitch(cfg.Enabled, v =>
        {
            cfg.Enabled = v;
            AppSettings.Shared.NotifyChanged(servicesChanged: true);
            RenderCurrentTab();
        });

        Grid.SetColumn(badge, 0);
        Grid.SetColumn(nameCol, 1);
        Grid.SetColumn(testBtnRef, 2);
        Grid.SetColumn(enabledSwitch, 3);
        topRow.Children.Add(badge);
        topRow.Children.Add(nameCol);
        topRow.Children.Add(testBtnRef);
        topRow.Children.Add(enabledSwitch);

        headerStack.Children.Add(topRow);
        headerStack.Children.Add(testBanner);
        page.Children.Add(UiControls.SettingsCard(null, headerStack));

        switch (cfg.Type)
        {
            case ServiceType.Google:
                page.Children.Add(BuildInfoCard("使用 Google 翻译网页接口，无需 API Key。若当前网络环境无法直连，将自动跟随 Windows 系统代理。"));
                break;
            case ServiceType.Bing:
                page.Children.Add(BuildInfoCard("使用 Microsoft Edge 官方免费翻译接口，无需 API Key，支持主流语种且国内通常可直接访问。"));
                break;
            case ServiceType.Apple:
                page.Children.Add(BuildInfoCard("Apple 系统离线翻译仅在 macOS 26+ 上可用。在 Windows 端请启用 Microsoft / Bing 翻译、Google 翻译或 AI 服务。"));
                break;
            case ServiceType.DeepL:
                var deeplPanel = new StackPanel();
                deeplPanel.Children.Add(UiControls.SettingsRow("API Key", BuildApiKeyEditor(cfg.ApiKey, v => { cfg.ApiKey = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); })));
                deeplPanel.Children.Add(UiControls.OpticalHairline());
                var deeplUrl = UiControls.StyledTextBox(cfg.BaseUrl, "自动识别 Free / Pro Key", width: 250);
                deeplUrl.TextChanged += (_, _) => { cfg.BaseUrl = deeplUrl.Text; AppSettings.Shared.NotifyChanged(servicesChanged: true); };
                deeplPanel.Children.Add(UiControls.SettingsRow("接口地址", deeplUrl, "留空时自动根据 Key 后缀识别 Free / Pro"));
                page.Children.Add(UiControls.SettingsCard("DeepL API", deeplPanel));
                break;
            case ServiceType.OpenAI:
            case ServiceType.Claude:
                page.Children.Add(BuildAiConnectionCard(cfg));
                page.Children.Add(BuildAiPurposeCard(cfg));
                page.Children.Add(BuildAiAdvancedCard(cfg));
                break;
        }

        return new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = page };
    }

    private UIElement BuildInfoCard(string text)
    {
        var tb = new TextBlock
        {
            Text = text,
            FontSize = 12.5,
            Foreground = ThemePalette.SecondaryText,
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(14)
        };
        return UiControls.SettingsCard(null, tb);
    }

    private UIElement BuildAiConnectionCard(ServiceConfig cfg)
    {
        var panel = new StackPanel();

        if (cfg.Type == ServiceType.OpenAI)
        {
            var openAiPresets = ProviderPreset.AI.Where(p => p.Type == ServiceType.OpenAI).ToList();
            var matched = ProviderPreset.Matching(cfg);
            var presetCombo = new ComboBox { Width = 220 };
            foreach (var p in openAiPresets) presetCombo.Items.Add(p.Name);
            presetCombo.SelectedIndex = Math.Max(0, openAiPresets.FindIndex(p => p.Id == (matched?.Id ?? "custom")));
            presetCombo.SelectionChanged += (_, _) =>
            {
                if (presetCombo.SelectedIndex >= 0 && presetCombo.SelectedIndex < openAiPresets.Count)
                {
                    var chosen = openAiPresets[presetCombo.SelectedIndex];
                    cfg.ApplyProvider(chosen);
                    AppSettings.Shared.NotifyChanged(servicesChanged: true);
                    RenderCurrentTab();
                }
            };
            panel.Children.Add(UiControls.SettingsRow("服务商预设", presetCombo));
            panel.Children.Add(UiControls.OpticalHairline());

            if (matched is null)
            {
                var urlBox = UiControls.StyledTextBox(cfg.BaseUrl, "https://example.com/v1", width: 250);
                urlBox.TextChanged += (_, _) => { cfg.BaseUrl = urlBox.Text; AppSettings.Shared.NotifyChanged(servicesChanged: true); };
                panel.Children.Add(UiControls.SettingsRow("接口地址", urlBox));
                panel.Children.Add(UiControls.OpticalHairline());
            }
        }

        panel.Children.Add(UiControls.SettingsRow("API Key", BuildApiKeyEditor(cfg.ApiKey, v => { cfg.ApiKey = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); })));
        panel.Children.Add(UiControls.OpticalHairline());

        var modelRow = new StackPanel { Orientation = Orientation.Horizontal };
        var modelBox = UiControls.StyledTextBox(cfg.Model, "输入模型 ID", width: 210);
        modelBox.TextChanged += (_, _) => { cfg.Model = modelBox.Text; AppSettings.Shared.NotifyChanged(servicesChanged: true); };
        modelRow.Children.Add(modelBox);

        var presetModels = ProviderPreset.Matching(cfg)?.Models ?? [];
        if (presetModels.Count > 0)
        {
            Button? pickBtn = null;
            pickBtn = UiControls.PillButton("▾", () =>
            {
                var menu = new ContextMenu();
                foreach (var m in presetModels)
                {
                    var captured = m;
                    var item = new MenuItem { Header = captured };
                    item.Click += (_, _) => { modelBox.Text = captured; };
                    menu.Items.Add(item);
                }
                menu.PlacementTarget = pickBtn;
                menu.Placement = PlacementMode.Bottom;
                menu.IsOpen = true;
            }, "选择常用模型", padding: new Thickness(8, 4, 8, 4), cornerRadius: 8);
            pickBtn.Margin = new Thickness(6, 0, 0, 0);
            modelRow.Children.Add(pickBtn);
        }

        panel.Children.Add(UiControls.SettingsRow("模型名称", modelRow));
        return UiControls.SettingsCard("连接配置", panel);
    }

    private UIElement BuildAiPurposeCard(ServiceConfig cfg)
    {
        var panel = new StackPanel();
        var currentPurpose = PromptPreset.Match(cfg);
        var currentId = currentPurpose?.Id ?? "custom";

        var top = new StackPanel { Margin = new Thickness(14, 12, 14, 12) };
        var segBar = new WrapPanel();

        foreach (var preset in PromptPreset.All)
        {
            var captured = preset;
            var active = currentId == captured.Id;
            var b = UiControls.PillButton(captured.Title, () =>
            {
                cfg.ApplyPurpose(captured);
                AppSettings.Shared.NotifyChanged(servicesChanged: true);
                RenderCurrentTab();
            }, prominent: active, padding: new Thickness(11, 4.5, 11, 4.5), cornerRadius: 10);
            b.Margin = new Thickness(0, 0, 6, 4);
            segBar.Children.Add(b);
        }

        var customActive = currentId == "custom";
        var customBtn = UiControls.PillButton("自定义", () => { }, prominent: customActive, padding: new Thickness(11, 4.5, 11, 4.5), cornerRadius: 10);
        customBtn.Margin = new Thickness(0, 0, 0, 4);
        segBar.Children.Add(customBtn);
        top.Children.Add(segBar);

        if (currentPurpose is not null)
        {
            top.Children.Add(new TextBlock
            {
                Text = currentPurpose.Summary,
                FontSize = 12,
                Foreground = ThemePalette.SecondaryText,
                Margin = new Thickness(2, 6, 0, 0)
            });
        }

        panel.Children.Add(top);
        panel.Children.Add(UiControls.OpticalHairline());
        panel.Children.Add(UiControls.SettingsRow(
            "仅点击标签时请求",
            UiControls.ToggleSwitch(cfg.ManualTrigger, v => { cfg.ManualTrigger = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); }),
            "不在默认翻译时自动消耗 Token，适合解释、润色等按需服务"));
        panel.Children.Add(UiControls.OpticalHairline());

        var promptsBody = new StackPanel { Margin = new Thickness(0, 8, 0, 4) };
        promptsBody.Children.Add(MakePromptArea("系统提示词", cfg.SystemPrompt, 68, v => { cfg.SystemPrompt = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); }));
        promptsBody.Children.Add(MakePromptArea("用户提示词", cfg.UserPrompt, 86, v => { cfg.UserPrompt = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); }));
        promptsBody.Children.Add(MakePromptArea("单词 / 短语专用提示词（留空则沿用上方）", cfg.WordPrompt, 72, v => { cfg.WordPrompt = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); }));

        var varsRow = new WrapPanel { Margin = new Thickness(0, 6, 0, 0) };
        varsRow.Children.Add(new TextBlock
        {
            Text = "可用变量：",
            FontSize = 11,
            Foreground = ThemePalette.SecondaryText,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 4, 0)
        });
        foreach (var token in new[] { "{text}", "{from}", "{to}", "{from_zh}", "{to_zh}" })
        {
            var chip = UiControls.GlassKeycap(token);
            chip.Margin = new Thickness(0, 0, 5, 0);
            varsRow.Children.Add(chip);
        }
        promptsBody.Children.Add(varsRow);

        var expander = new Expander
        {
            Header = new TextBlock { Text = "自定义提示词", FontSize = 13, FontWeight = FontWeights.Medium, Foreground = ThemePalette.PrimaryText },
            IsExpanded = customActive,
            Margin = new Thickness(14, 8, 14, 10),
            Content = promptsBody
        };
        panel.Children.Add(expander);

        return UiControls.SettingsCard("AI 用途与提示词", panel);
    }

    private UIElement BuildAiAdvancedCard(ServiceConfig cfg)
    {
        var body = new StackPanel { Margin = new Thickness(0, 10, 0, 4) };

        var urlBox = UiControls.StyledTextBox(cfg.BaseUrl, width: 260);
        urlBox.TextChanged += (_, _) => { cfg.BaseUrl = urlBox.Text; AppSettings.Shared.NotifyChanged(servicesChanged: true); };
        body.Children.Add(UiControls.SettingsRow("接口地址", urlBox));

        var tempRow = MakeSliderWithBadge(cfg.Temperature, 0, 1.5, 0.05, "", v => { cfg.Temperature = Math.Round(v, 2); AppSettings.Shared.NotifyChanged(servicesChanged: true); }, format: "0.00");
        tempRow.IsEnabled = cfg.SendTemperature;
        tempRow.Opacity = cfg.SendTemperature ? 1.0 : 0.45;

        body.Children.Add(UiControls.SettingsRow("发送 temperature", UiControls.ToggleSwitch(cfg.SendTemperature, v =>
        {
            cfg.SendTemperature = v;
            tempRow.IsEnabled = v;
            tempRow.Opacity = v ? 1.0 : 0.45;
            AppSettings.Shared.NotifyChanged(servicesChanged: true);
        }), cfg.Type == ServiceType.Claude ? "Claude Opus 5 / Sonnet 5 不接受 temperature 参数，建议保持关闭" : null));
        body.Children.Add(UiControls.SettingsRow("Temperature 数值", tempRow));

        var maxTokBox = UiControls.StyledTextBox(cfg.MaxTokens.ToString(), width: 100);
        maxTokBox.TextChanged += (_, _) =>
        {
            if (int.TryParse(maxTokBox.Text, out var n) && n > 0)
            {
                cfg.MaxTokens = n;
                AppSettings.Shared.NotifyChanged(servicesChanged: true);
            }
        };
        body.Children.Add(UiControls.SettingsRow("最大输出 tokens", maxTokBox));

        var extraArea = MakePromptArea("附加请求体 JSON，例如 {\"enable_thinking\": false}", cfg.ExtraBody, 50, v => { cfg.ExtraBody = v; AppSettings.Shared.NotifyChanged(servicesChanged: true); }, mono: true);
        extraArea.Margin = new Thickness(14, 6, 14, 4);
        body.Children.Add(extraArea);

        var expander = new Expander
        {
            Header = new TextBlock { Text = "高级请求参数", FontSize = 13, FontWeight = FontWeights.Medium, Foreground = ThemePalette.PrimaryText },
            Margin = new Thickness(14, 10, 14, 10),
            Content = body
        };
        return UiControls.SettingsCard(null, expander);
    }

    private static UIElement BuildApiKeyEditor(string initial, Action<string> onChanged)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal };
        var pwd = new PasswordBox
        {
            Password = initial,
            Width = 220,
            FontFamily = UiControls.MonoFont,
            FontSize = 12,
            Foreground = ThemePalette.PrimaryText,
            Background = ThemePalette.SubtleFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(1),
            Padding = new Thickness(8, 5, 8, 5),
            VerticalContentAlignment = VerticalAlignment.Center
        };
        var plain = UiControls.StyledTextBox(initial, "sk-…", width: 220, mono: true);
        plain.Visibility = Visibility.Collapsed;

        var syncing = false;
        pwd.PasswordChanged += (_, _) =>
        {
            if (syncing) return;
            syncing = true;
            plain.Text = pwd.Password;
            syncing = false;
            onChanged(pwd.Password);
        };
        plain.TextChanged += (_, _) =>
        {
            if (syncing) return;
            syncing = true;
            pwd.Password = plain.Text;
            syncing = false;
            onChanged(plain.Text);
        };

        var visible = false;
        var eye = UiControls.IconButton("👁", () =>
        {
            visible = !visible;
            pwd.Visibility = visible ? Visibility.Collapsed : Visibility.Visible;
            plain.Visibility = visible ? Visibility.Visible : Visibility.Collapsed;
        }, "显示/隐藏 API Key", size: 28, fontSize: 12);
        eye.Margin = new Thickness(4, 0, 0, 0);

        row.Children.Add(pwd);
        row.Children.Add(plain);
        row.Children.Add(eye);
        return row;
    }

    private static StackPanel MakePromptArea(string label, string initial, double height, Action<string> onChanged, bool mono = false)
    {
        var panel = new StackPanel { Margin = new Thickness(0, 0, 0, 8) };
        panel.Children.Add(new TextBlock
        {
            Text = label,
            FontSize = 11.5,
            Foreground = ThemePalette.SecondaryText,
            Margin = new Thickness(0, 0, 0, 4)
        });
        var tb = UiControls.StyledTextBox(initial, multiline: true, mono: mono);
        tb.Height = height;
        tb.TextChanged += (_, _) => onChanged(tb.Text);
        panel.Children.Add(tb);
        return panel;
    }

    private void OpenAddServiceMenu(Button anchor)
    {
        var menu = new ContextMenu();
        var aiHeader = new MenuItem { Header = "── AI 服务 ──", IsEnabled = false };
        menu.Items.Add(aiHeader);
        foreach (var preset in ProviderPreset.AI)
        {
            var captured = preset;
            var item = new MenuItem { Header = captured.Name };
            item.Click += (_, _) => AddProviderPreset(captured);
            menu.Items.Add(item);
        }

        menu.Items.Add(new Separator());
        var tradHeader = new MenuItem { Header = "── 传统翻译 ──", IsEnabled = false };
        menu.Items.Add(tradHeader);
        foreach (var type in new[] { ServiceType.Bing, ServiceType.Google, ServiceType.DeepL })
        {
            var captured = type;
            var item = new MenuItem { Header = captured.Title() };
            item.Click += (_, _) =>
            {
                var cfg = ServiceConfig.MakeDefault(captured);
                AppSettings.Shared.Data.Services.Add(cfg);
                _selectedServiceId = cfg.Id;
                AppSettings.Shared.NotifyChanged(servicesChanged: true);
                RenderCurrentTab();
            };
            menu.Items.Add(item);
        }

        menu.PlacementTarget = anchor;
        menu.Placement = PlacementMode.Bottom;
        menu.IsOpen = true;
    }

    private void AddProviderPreset(ProviderPreset provider)
    {
        var cfg = ServiceConfig.MakeDefault(provider.Type);
        cfg.Name = provider.Id == "custom" ? "AI 服务" : provider.Name;
        cfg.BaseUrl = provider.BaseUrl;
        cfg.Model = provider.Model;
        // 复用同一服务商的 API Key
        var existing = AppSettings.Shared.Data.Services.FirstOrDefault(s =>
            s.Type == provider.Type && s.BaseUrl == provider.BaseUrl && !string.IsNullOrEmpty(s.ApiKey));
        if (existing is not null) cfg.ApiKey = existing.ApiKey;

        AppSettings.Shared.Data.Services.Add(cfg);
        _selectedServiceId = cfg.Id;
        AppSettings.Shared.NotifyChanged(servicesChanged: true);
        RenderCurrentTab();
    }

    private void MoveService(int from, int to)
    {
        var list = AppSettings.Shared.Data.Services;
        if (from < 0 || from >= list.Count || to < 0 || to >= list.Count) return;
        var item = list[from];
        list.RemoveAt(from);
        list.Insert(to, item);
        AppSettings.Shared.NotifyChanged(servicesChanged: true);
        RenderCurrentTab();
    }

    private void DuplicateService(Guid id)
    {
        var list = AppSettings.Shared.Data.Services;
        var idx = list.FindIndex(x => x.Id == id);
        if (idx < 0) return;
        var copy = list[idx].Clone(newId: true);
        copy.Name += " 副本";
        list.Insert(idx + 1, copy);
        _selectedServiceId = copy.Id;
        AppSettings.Shared.NotifyChanged(servicesChanged: true);
        RenderCurrentTab();
    }

    private void RemoveService(Guid id)
    {
        var list = AppSettings.Shared.Data.Services;
        var idx = list.FindIndex(x => x.Id == id);
        if (idx < 0) return;
        list.RemoveAt(idx);
        if (_selectedServiceId == id)
        {
            _selectedServiceId = list.Count > 0 ? list[Math.Min(idx, list.Count - 1)].Id : null;
        }
        AppSettings.Shared.NotifyChanged(servicesChanged: true);
        RenderCurrentTab();
    }

    private static string ServiceSubtitle(ServiceConfig svc)
    {
        if (!svc.Type.IsAI()) return svc.Type.Title();
        var purpose = PromptPreset.Match(svc)?.Title ?? "自定义提示词";
        return svc.ManualTrigger ? $"{purpose} · 按需" : purpose;
    }

    private static async Task RunServiceTestAsync(ServiceConfig cfg, Button testBtn, Border banner, TextBox bannerText)
    {
        testBtn.IsEnabled = false;
        if (testBtn.Content is Border b && b.Child is TextBlock tb) tb.Text = "测试中…";
        banner.Visibility = Visibility.Collapsed;

        const string sample = "The quick brown fox jumps over the lazy dog.";
        var det = LanguageDetector.Detect(sample);
        var s = AppSettings.Shared.Data;
        var to = LanguageExtensions.ResolveTarget(det, primary: s.PrimaryLanguage, secondary: s.SecondaryLanguage);
        var req = new TranslateRequest(sample, Coc.Core.Languages.Language.Auto, det, to, TextProcessor.IsWordLike(sample));

        var sw = Stopwatch.StartNew();
        try
        {
            var output = await TranslatorHub.TranslateAsync(cfg.Clone(), req);
            banner.Background = new SolidColorBrush(Color.FromArgb(0x1C, 0x22, 0xC5, 0x5E));
            banner.BorderBrush = new SolidColorBrush(Color.FromArgb(0x50, 0x22, 0xC5, 0x5E));
            bannerText.Foreground = ThemePalette.PrimaryText;
            bannerText.Text = $"✓ {sw.Elapsed.TotalSeconds:0.0} 秒 · {output}";
            banner.Visibility = Visibility.Visible;
        }
        catch (Exception ex)
        {
            banner.Background = new SolidColorBrush(Color.FromArgb(0x1C, 0xEF, 0x44, 0x44));
            banner.BorderBrush = new SolidColorBrush(Color.FromArgb(0x50, 0xEF, 0x44, 0x44));
            bannerText.Foreground = ThemePalette.DangerBrush;
            bannerText.Text = $"✕ {ex.Message}";
            banner.Visibility = Visibility.Visible;
        }
        finally
        {
            testBtn.IsEnabled = true;
            if (testBtn.Content is Border b2 && b2.Child is TextBlock tb2) tb2.Text = "⚡ 测试";
        }
    }

    // ==================== 3. 快捷键 ====================

    private UIElement BuildShortcutsPage()
    {
        var page = new StackPanel { Margin = new Thickness(26, 24, 26, 28) };
        page.Children.Add(UiControls.SettingsPageHeader("快捷键", "自定义全局呼出热键，随时随地一键划词、截图与翻译"));

        var globalPanel = new StackPanel();
        var glyphs = new Dictionary<HotkeyAction, string>
        {
            [HotkeyAction.Selection] = "I",
            [HotkeyAction.Input] = "⌨",
            [HotkeyAction.Screenshot] = "⬚",
            [HotkeyAction.Clipboard] = "⧉",
            [HotkeyAction.Ocr] = "T",
            [HotkeyAction.Replace] = "⇄"
        };

        for (var i = 0; i < HotkeyActionExtensions.All.Count; i++)
        {
            var action = HotkeyActionExtensions.All[i];
            var recorder = new ShortcutRecorderButton(action);
            globalPanel.Children.Add(UiControls.SettingsRow(
                action.Title(),
                recorder,
                action.Detail(),
                UiControls.ActionIconBadge(glyphs[action], ThemePalette.ActionTint(action))));
            if (i < HotkeyActionExtensions.All.Count - 1)
            {
                globalPanel.Children.Add(UiControls.OpticalHairline());
            }
        }
        page.Children.Add(UiControls.SettingsCard(
            "全局快捷键",
            globalPanel,
            "点击录制胶囊后按下组合键即可生效；按 Esc 取消录制，按 Backspace / Delete 清除当前绑定。"));

        var localShortcuts = new (string Key, string Desc)[]
        {
            ("Enter / Shift+Enter", "翻译 / 换行"),
            ("Esc", "停止朗读 / 关闭窗口"),
            ("Ctrl+P", "钉住窗口"),
            ("Ctrl+S", "收藏结果"),
            ("Ctrl+R", "重新翻译"),
            ("Ctrl+K", "清空输入"),
            ("Ctrl+[ / Ctrl+]", "切换服务标签"),
            ("Ctrl+\\", "聚焦 / 分栏对比"),
            ("Ctrl+1 … Ctrl+9", "复制第 N 个结果"),
            ("Ctrl+Shift+C", "复制当前标签结果"),
            ("Ctrl+Y", "历史记录与收藏"),
            ("Ctrl+,", "偏好设置")
        };

        var grid = new UniformGrid { Columns = 2, Margin = new Thickness(12) };
        foreach (var (key, desc) in localShortcuts)
        {
            var row = new Grid();
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.Children.Add(new TextBlock
            {
                Text = desc,
                FontSize = 12.5,
                Foreground = ThemePalette.PrimaryText,
                VerticalAlignment = VerticalAlignment.Center
            });
            var kc = UiControls.GlassKeycap(key);
            Grid.SetColumn(kc, 1);
            row.Children.Add(kc);

            grid.Children.Add(new Border
            {
                CornerRadius = new CornerRadius(8),
                Background = ThemePalette.SubtleFill,
                Padding = new Thickness(10, 6.5, 10, 6.5),
                Margin = new Thickness(4),
                Child = row
            });
        }
        page.Children.Add(UiControls.SettingsCard("翻译窗口内快捷键", grid));

        return new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = page };
    }

    // ==================== 4. 高级 ====================

    private UIElement BuildAdvancedPage()
    {
        var s = AppSettings.Shared.Data;
        var page = new StackPanel { Margin = new Thickness(26, 24, 26, 28) };
        page.Children.Add(UiControls.SettingsPageHeader("高级", "文本预处理、Windows OCR 语言偏好与本地数据管理"));

        // 取词与文本处理
        var textPanel = new StackPanel();
        textPanel.Children.Add(UiControls.SettingsRow(
            "取词失败时通过 Ctrl+C 兜底",
            UiControls.ToggleSwitch(s.UseCopyFallback, v => { s.UseCopyFallback = v; AppSettings.Shared.NotifyChanged(); }),
            "当 UI Automation 无法读取选区时自动模拟 Ctrl+C，并在读取后立即恢复原剪贴板"));
        textPanel.Children.Add(UiControls.OpticalHairline());
        textPanel.Children.Add(UiControls.SettingsRow("去除首尾空白", UiControls.ToggleSwitch(s.TrimWhitespace, v => { s.TrimWhitespace = v; AppSettings.Shared.NotifyChanged(); })));
        textPanel.Children.Add(UiControls.OpticalHairline());
        textPanel.Children.Add(UiControls.SettingsRow("拆分代码标识符", UiControls.ToggleSwitch(s.SplitIdentifiers, v => { s.SplitIdentifiers = v; AppSettings.Shared.NotifyChanged(); }), "例如 getUserName → get user name"));
        textPanel.Children.Add(UiControls.OpticalHairline());
        textPanel.Children.Add(UiControls.SettingsRow("合并段落内的硬换行", UiControls.ToggleSwitch(s.MergeLineBreaks, v => { s.MergeLineBreaks = v; AppSettings.Shared.NotifyChanged(); }), "适合从 PDF 复制出来的断行文本"));
        page.Children.Add(UiControls.SettingsCard("取词与文本处理", textPanel));

        // 截图 OCR
        var ocrPanel = new StackPanel();
        ocrPanel.Children.Add(UiControls.SettingsRow("将同一段落的多行合并", UiControls.ToggleSwitch(s.OcrMergeParagraphs, v => { s.OcrMergeParagraphs = v; AppSettings.Shared.NotifyChanged(); })));
        ocrPanel.Children.Add(UiControls.OpticalHairline());
        ocrPanel.Children.Add(UiControls.SettingsRow("静默 OCR 完成后显示提示", UiControls.ToggleSwitch(s.OcrShowHud, v => { s.OcrShowHud = v; AppSettings.Shared.NotifyChanged(); })));
        ocrPanel.Children.Add(UiControls.OpticalHairline());

        var ocrLangSection = new StackPanel { Margin = new Thickness(14) };
        var installedOcr = OcrService.AvailableLanguages();
        ocrLangSection.Children.Add(new TextBlock
        {
            Text = $"优先识别语言（已选 {s.OcrLanguages.Count} 种 · 系统已安装 Windows OCR：{string.Join("、", installedOcr.Select(x => x.Tag))}）",
            FontSize = 12,
            Foreground = ThemePalette.SecondaryText,
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 10)
        });
        var langChips = new WrapPanel();
        foreach (var lang in LanguageExtensions.Concrete.Where(l => l.OcrCode() is not null))
        {
            var captured = lang;
            var active = s.OcrLanguages.Contains(captured);
            var chip = UiControls.PillButton((active ? "✓ " : "") + captured.DisplayName(), () =>
            {
                if (s.OcrLanguages.Contains(captured)) s.OcrLanguages.Remove(captured);
                else s.OcrLanguages.Add(captured);
                AppSettings.Shared.NotifyChanged();
                RenderCurrentTab();
            }, prominent: active, padding: new Thickness(10, 4.5, 10, 4.5), cornerRadius: 11);
            chip.Margin = new Thickness(0, 0, 6, 6);
            langChips.Children.Add(chip);
        }
        ocrLangSection.Children.Add(langChips);
        ocrPanel.Children.Add(ocrLangSection);
        page.Children.Add(UiControls.SettingsCard("截图 OCR（Windows 原生离线识别）", ocrPanel, "如需更多离线 OCR 语言，可在「Windows 设置 → 时间和语言 → 语言」中安装对应语言包。"));

        // 历史记录
        var histPanel = new StackPanel();
        histPanel.Children.Add(UiControls.SettingsRow("保存翻译历史", UiControls.ToggleSwitch(s.HistoryEnabled, v => { s.HistoryEnabled = v; AppSettings.Shared.NotifyChanged(); })));
        histPanel.Children.Add(UiControls.OpticalHairline());

        var limits = new[] { 200, 500, 1000, 3000, 10000 };
        var limitCombo = new ComboBox { Width = 120 };
        foreach (var lim in limits) limitCombo.Items.Add($"{lim} 条");
        limitCombo.SelectedIndex = Math.Max(0, Array.IndexOf(limits, s.HistoryLimit));
        limitCombo.SelectionChanged += (_, _) =>
        {
            if (limitCombo.SelectedIndex >= 0)
            {
                s.HistoryLimit = limits[limitCombo.SelectedIndex];
                AppSettings.Shared.NotifyChanged();
            }
        };
        histPanel.Children.Add(UiControls.SettingsRow("最多保留条数", limitCombo));
        histPanel.Children.Add(UiControls.OpticalHairline());

        var histCount = HistoryStore.Shared.Items.Count;
        var favCount = HistoryStore.Shared.Items.Count(x => x.Favorite);
        var histActions = new StackPanel { Orientation = Orientation.Horizontal };
        var viewBtn = UiControls.PillButton("查看", _onOpenHistory);
        viewBtn.Margin = new Thickness(0, 0, 8, 0);
        var clearBtn = UiControls.PillButton("清空", () =>
        {
            if (MessageBox.Show("确定清空非收藏的历史记录吗？收藏条目将保留。", "清空历史记录", MessageBoxButton.OKCancel, MessageBoxImage.Question) == MessageBoxResult.OK)
            {
                HistoryStore.Shared.Clear(keepFavorites: true);
                RenderCurrentTab();
            }
        }, destructive: true);
        histActions.Children.Add(viewBtn);
        histActions.Children.Add(clearBtn);
        histPanel.Children.Add(UiControls.SettingsRow("当前存储", histActions, $"共 {histCount} 条记录，其中收藏 {favCount} 条"));
        page.Children.Add(UiControls.SettingsCard("历史记录", histPanel));

        // 配置与数据
        var dataMsg = new TextBlock { FontSize = 11.5, Foreground = ThemePalette.SecondaryText, Margin = new Thickness(0, 8, 0, 0), Visibility = Visibility.Collapsed };
        var dataBtns = new WrapPanel();
        var expBtn = UiControls.PillButton("导出配置…", () =>
        {
            var dlg = new SaveFileDialog { FileName = "Coc-settings.json", Filter = "JSON 文件 (*.json)|*.json" };
            if (dlg.ShowDialog() == true)
            {
                try
                {
                    AppSettings.Shared.ExportSettings(dlg.FileName);
                    dataMsg.Text = $"已导出到 {dlg.FileName}";
                    dataMsg.Visibility = Visibility.Visible;
                }
                catch (Exception ex) { dataMsg.Text = ex.Message; dataMsg.Visibility = Visibility.Visible; }
            }
        });
        expBtn.Margin = new Thickness(0, 0, 8, 0);
        var impBtn = UiControls.PillButton("导入配置…", () =>
        {
            var dlg = new OpenFileDialog { Filter = "JSON 文件 (*.json)|*.json" };
            if (dlg.ShowDialog() == true)
            {
                try
                {
                    AppSettings.Shared.ImportSettings(dlg.FileName);
                    HotkeyManager.Shared.Reload();
                    dataMsg.Text = "导入成功（兼容 macOS 导出的服务配置）";
                    dataMsg.Visibility = Visibility.Visible;
                    RefreshSidebar();
                }
                catch (Exception ex) { dataMsg.Text = $"导入失败：{ex.Message}"; dataMsg.Visibility = Visibility.Visible; }
            }
        });
        impBtn.Margin = new Thickness(0, 0, 8, 0);
        var openFolderBtn = UiControls.PillButton("打开数据目录", () =>
            Process.Start(new ProcessStartInfo("explorer.exe", AppPaths.SupportDir) { UseShellExecute = true }));
        openFolderBtn.Margin = new Thickness(0, 0, 8, 0);
        var openLogBtn = UiControls.PillButton("打开划词日志目录", () =>
            Process.Start(new ProcessStartInfo("explorer.exe", AppPaths.LogsDir) { UseShellExecute = true }));

        dataBtns.Children.Add(expBtn);
        dataBtns.Children.Add(impBtn);
        dataBtns.Children.Add(openFolderBtn);
        dataBtns.Children.Add(openLogBtn);

        var dataBody = new StackPanel { Margin = new Thickness(14), Children = { dataBtns, dataMsg } };
        page.Children.Add(UiControls.SettingsCard("配置与数据", dataBody, "导出的配置文件包含 API Key，请妥善保管；支持直接导入 macOS 版 Coc 导出的 JSON 配置。"));

        // 关于
        var aboutGrid = new Grid { Margin = new Thickness(14) };
        aboutGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        aboutGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        aboutGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var aboutIcon = new Image { Source = AppIconFactory.CreateImageSource(64), Width = 36, Height = 36 };
        var aboutText = new StackPanel { Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
        aboutText.Children.Add(new TextBlock { Text = "Coc 翻译", FontSize = 14, FontWeight = FontWeights.Bold, Foreground = ThemePalette.PrimaryText });
        aboutText.Children.Add(new TextBlock { Text = "Windows 原生适配版 · .NET 8 WPF + Win32 + WinRT OCR", FontSize = 11.5, Foreground = ThemePalette.SecondaryText });
        var welcomeBtn = UiControls.PillButton("查看欢迎引导", _onOpenWelcome);

        Grid.SetColumn(aboutIcon, 0);
        Grid.SetColumn(aboutText, 1);
        Grid.SetColumn(welcomeBtn, 2);
        aboutGrid.Children.Add(aboutIcon);
        aboutGrid.Children.Add(aboutText);
        aboutGrid.Children.Add(welcomeBtn);
        page.Children.Add(UiControls.SettingsCard("关于", aboutGrid));

        return new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = page };
    }

    private static ComboBox MakeLanguageCombo(Language current, Action<Language> onChanged)
    {
        var combo = new ComboBox { Width = 150 };
        var list = LanguageExtensions.Concrete;
        foreach (var l in list) combo.Items.Add(l.DisplayName());
        combo.SelectedIndex = Math.Max(0, list.ToList().IndexOf(current));
        combo.SelectionChanged += (_, _) =>
        {
            if (combo.SelectedIndex >= 0 && combo.SelectedIndex < list.Count)
                onChanged(list[combo.SelectedIndex]);
        };
        return combo;
    }

    private static ComboBox MakePositionCombo(WindowPosition current, Action<WindowPosition> onChanged)
    {
        var combo = new ComboBox { Width = 150 };
        var list = WindowPositionExtensions.All;
        foreach (var p in list) combo.Items.Add(p.Title());
        combo.SelectedIndex = Math.Max(0, list.ToList().IndexOf(current));
        combo.SelectionChanged += (_, _) =>
        {
            if (combo.SelectedIndex >= 0 && combo.SelectedIndex < list.Count)
                onChanged(list[combo.SelectedIndex]);
        };
        return combo;
    }

    private static StackPanel MakeSliderWithBadge(double value, double min, double max, double step, string unit, Action<double> onChanged, string format = "0")
    {
        var panel = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        var badgeText = new TextBlock
        {
            Text = string.IsNullOrEmpty(unit) ? value.ToString(format) : $"{value.ToString(format)} {unit}",
            FontSize = 11.5,
            FontWeight = FontWeights.SemiBold,
            Foreground = ThemePalette.PrimaryText,
            HorizontalAlignment = HorizontalAlignment.Center
        };
        var badge = new Border
        {
            MinWidth = 58,
            CornerRadius = new CornerRadius(7),
            Padding = new Thickness(7, 3, 7, 3),
            Background = ThemePalette.SubtleFill,
            Margin = new Thickness(10, 0, 0, 0),
            Child = badgeText
        };
        var slider = new Slider
        {
            Width = 155,
            Minimum = min,
            Maximum = max,
            Value = Math.Clamp(value, min, max),
            TickFrequency = step,
            IsSnapToTickEnabled = true,
            VerticalAlignment = VerticalAlignment.Center
        };
        slider.ValueChanged += (_, e) =>
        {
            badgeText.Text = string.IsNullOrEmpty(unit) ? e.NewValue.ToString(format) : $"{e.NewValue.ToString(format)} {unit}";
            onChanged(e.NewValue);
        };
        panel.Children.Add(slider);
        panel.Children.Add(badge);
        return panel;
    }
}
