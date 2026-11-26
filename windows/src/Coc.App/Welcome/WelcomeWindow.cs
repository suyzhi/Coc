using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Coc.App.Components;
using Coc.App.Theme;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Capture;
using Coc.Platform.Hotkey;
using Coc.Platform.System;
using Brushes = System.Windows.Media.Brushes;
using Color = System.Windows.Media.Color;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Orientation = System.Windows.Controls.Orientation;

namespace Coc.App.Welcome;

/// <summary>首次启动欢迎引导页：环境检测 → 可选填写 DeepSeek Key → 开始使用。</summary>
public sealed class WelcomeWindow : Window
{
    private readonly Action _onDone;
    private readonly PasswordBox _keyBox;

    public WelcomeWindow(Action onDone)
    {
        _onDone = onDone;

        Title = "欢迎使用 Coc 翻译";
        Icon = AppIconFactory.CreateImageSource(64);
        Width = 470;
        Height = 570;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = ThemePalette.WindowBackground;

        SourceInitialized += (_, _) => WindowsTheme.ApplyStandardChrome(this);

        var root = new Grid { Margin = new Thickness(26, 24, 26, 24) };
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        // 顶部品牌区
        var hero = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 6, 0, 20) };
        hero.Children.Add(new Image
        {
            Source = AppIconFactory.CreateImageSource(128),
            Width = 72,
            Height = 72,
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 0, 0, 12)
        });
        hero.Children.Add(new TextBlock
        {
            Text = "欢迎使用 Coc 翻译",
            FontSize = 22,
            FontWeight = FontWeights.Bold,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.PrimaryText,
            HorizontalAlignment = HorizontalAlignment.Center
        });
        hero.Children.Add(new TextBlock
        {
            Text = "划词、截图、输入，随手翻译与 AI 解释",
            FontSize = 13,
            FontFamily = UiControls.UiFont,
            Foreground = ThemePalette.SecondaryText,
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 4, 0, 0)
        });

        // 状态检查与可选 AI Key 卡片
        var steps = new StackPanel();
        var ocrCount = OcrService.AvailableLanguages().Count;
        var hotkeyOk = HotkeyManager.Shared.Failures.Count == 0;

        steps.Children.Add(StepCard(
            "1",
            "划词与全局热键已就绪",
            hotkeyOk
                ? "使用 Windows UI Automation 与剪贴板无感恢复，无需额外权限"
                : "部分默认快捷键被占用，可在「偏好设置 → 快捷键」中修改",
            done: hotkeyOk));

        steps.Children.Add(StepCard(
            "2",
            "Windows 原生离线 OCR",
            ocrCount > 0
                ? $"已检测到 {ocrCount} 个系统 OCR 语言包，可直接截图翻译"
                : "未检测到 OCR 语言包，请在 Windows 语言设置中安装",
            done: ocrCount > 0));

        // 第 3 步：AI Key
        _keyBox = new PasswordBox
        {
            FontFamily = UiControls.MonoFont,
            FontSize = 12,
            Foreground = ThemePalette.PrimaryText,
            Background = ThemePalette.SubtleFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(1),
            Padding = new Thickness(8, 6, 8, 6),
            Margin = new Thickness(38, 8, 0, 0)
        };
        var aiCardBody = new StackPanel { Margin = new Thickness(12) };
        var aiRow = new StackPanel { Orientation = Orientation.Horizontal };
        aiRow.Children.Add(StepCircle("3", done: false));
        var aiTitles = new StackPanel { Margin = new Thickness(12, 0, 0, 0) };
        aiTitles.Children.Add(new TextBlock { Text = "AI 翻译（可选）", FontSize = 13, FontWeight = FontWeights.SemiBold, Foreground = ThemePalette.PrimaryText });
        aiTitles.Children.Add(new TextBlock { Text = "填入 DeepSeek API Key 即可启用，其他服务商可在设置中添加", FontSize = 11.5, Foreground = ThemePalette.SecondaryText, TextWrapping = TextWrapping.Wrap });
        aiRow.Children.Add(aiTitles);
        aiCardBody.Children.Add(aiRow);
        aiCardBody.Children.Add(_keyBox);

        steps.Children.Add(new Border
        {
            CornerRadius = new CornerRadius(12),
            Background = ThemePalette.CardSurface,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.9),
            Margin = new Thickness(0, 0, 0, 10),
            Child = aiCardBody
        });

        // 快捷键提示芯片
        var chips = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 10, 0, 0)
        };
        foreach (var (key, label) in new[] { ("Alt+D", "划词"), ("Alt+A", "输入"), ("Alt+S", "截图"), ("Alt+V", "剪贴板") })
        {
            var chip = new StackPanel { Margin = new Thickness(8, 0, 8, 0), HorizontalAlignment = HorizontalAlignment.Center };
            chip.Children.Add(new Border
            {
                CornerRadius = new CornerRadius(7),
                Padding = new Thickness(10, 5, 10, 5),
                Background = ThemePalette.CardSurface,
                BorderBrush = ThemePalette.CardBorder,
                BorderThickness = new Thickness(0.9),
                Child = new TextBlock
                {
                    Text = key,
                    FontSize = 12,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = ThemePalette.PrimaryText,
                    HorizontalAlignment = HorizontalAlignment.Center
                }
            });
            chip.Children.Add(new TextBlock
            {
                Text = label,
                FontSize = 11,
                Foreground = ThemePalette.SecondaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 4, 0, 0)
            });
            chips.Children.Add(chip);
        }

        // 开始使用按钮
        var startBtn = UiControls.PillButton("开始使用", Finish, prominent: true, padding: new Thickness(0, 10, 0, 10), cornerRadius: 12);
        startBtn.HorizontalAlignment = HorizontalAlignment.Stretch;
        if (startBtn.Content is Border sb && sb.Child is TextBlock stb)
        {
            stb.FontSize = 14;
            stb.HorizontalAlignment = HorizontalAlignment.Center;
        }

        Grid.SetRow(hero, 0);
        Grid.SetRow(steps, 1);
        Grid.SetRow(chips, 2);
        Grid.SetRow(startBtn, 4);

        root.Children.Add(hero);
        root.Children.Add(steps);
        root.Children.Add(chips);
        root.Children.Add(startBtn);
        Content = root;
    }

    private static Border StepCard(string number, string title, string detail, bool done)
    {
        var row = new Grid { Margin = new Thickness(12) };
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        var circle = StepCircle(number, done);
        var text = new StackPanel { Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
        text.Children.Add(new TextBlock { Text = title, FontSize = 13, FontWeight = FontWeights.SemiBold, Foreground = ThemePalette.PrimaryText });
        text.Children.Add(new TextBlock { Text = detail, FontSize = 11.5, Foreground = ThemePalette.SecondaryText, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 2, 0, 0) });

        Grid.SetColumn(circle, 0);
        Grid.SetColumn(text, 1);
        row.Children.Add(circle);
        row.Children.Add(text);

        return new Border
        {
            CornerRadius = new CornerRadius(12),
            Background = ThemePalette.CardSurface,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.9),
            Margin = new Thickness(0, 0, 0, 10),
            Child = row
        };
    }

    private static Border StepCircle(string num, bool done) => new()
    {
        Width = 26,
        Height = 26,
        CornerRadius = new CornerRadius(13),
        VerticalAlignment = VerticalAlignment.Center,
        Background = done
            ? ThemePalette.SuccessBrush
            : new SolidColorBrush(Color.FromArgb(0x28, ThemePalette.AccentColor.R, ThemePalette.AccentColor.G, ThemePalette.AccentColor.B)),
        Child = new TextBlock
        {
            Text = done ? "✓" : num,
            FontSize = 12,
            FontWeight = FontWeights.Bold,
            Foreground = done ? Brushes.White : ThemePalette.AccentBrush,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        }
    };

    private void Finish()
    {
        var key = _keyBox.Password.Trim();
        if (!string.IsNullOrEmpty(key))
        {
            var services = AppSettings.Shared.Data.Services;
            var existing = services.FirstOrDefault(s => s.Type == ServiceType.OpenAI && s.BaseUrl.Contains("deepseek", StringComparison.OrdinalIgnoreCase));
            if (existing is not null)
            {
                existing.ApiKey = key;
                existing.Enabled = true;
            }
            else
            {
                var cfg = ServiceConfig.MakeDefault(ServiceType.OpenAI);
                cfg.ApiKey = key;
                services.Add(cfg);
            }
            AppSettings.Shared.NotifyChanged(servicesChanged: true);
        }

        AppSettings.Shared.Data.Onboarded = true;
        AppSettings.Shared.SaveNow();
        _onDone();
    }
}
