using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Threading;
using Coc.App.Theme;
using Coc.Platform.Win32;
using Screen = System.Windows.Forms.Screen;

namespace Coc.App.Components;

/// <summary>屏幕中下方短暂出现的毛玻璃胶囊提示条（不抢占焦点、不拦截点击）。</summary>
public static class Toast
{
    private static Window? _window;
    private static DispatcherTimer? _hideTimer;

    public static void Show(string message, string kind = "ok")
    {
        var app = Application.Current;
        if (app is null) return;

        app.Dispatcher.Invoke(() =>
        {
            _hideTimer?.Stop();
            if (_window is not null)
            {
                try { _window.Close(); } catch { }
                _window = null;
            }

            var (glyph, tint) = kind switch
            {
                "star" => ("★", ThemePalette.GoldBrush),
                "error" => ("✕", ThemePalette.DangerBrush),
                "warn" => ("!", ThemePalette.WarningBrush),
                "ocr" => ("⬚", ThemePalette.AccentBrush),
                "busy" => ("◌", ThemePalette.AccentBrush),
                "info" => ("i", ThemePalette.AccentBrush),
                _ => ("✓", ThemePalette.SuccessBrush)
            };

            var iconBadge = new Border
            {
                Width = 20,
                Height = 20,
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Color.FromArgb(0x28, ((SolidColorBrush)tint).Color.R, ((SolidColorBrush)tint).Color.G, ((SolidColorBrush)tint).Color.B)),
                Child = new TextBlock
                {
                    Text = glyph,
                    FontSize = 11,
                    FontWeight = FontWeights.Bold,
                    Foreground = tint,
                    HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center
                }
            };

            var textBlock = new TextBlock
            {
                Text = message,
                FontSize = 13,
                FontWeight = FontWeights.Medium,
                Foreground = ThemePalette.PrimaryText,
                TextTrimming = TextTrimming.CharacterEllipsis,
                MaxWidth = 420,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(8, 0, 2, 0)
            };

            var stack = new StackPanel
            {
                Orientation = System.Windows.Controls.Orientation.Horizontal,
                Children = { iconBadge, textBlock }
            };

            var pill = new Border
            {
                CornerRadius = new CornerRadius(20),
                Padding = new Thickness(12, 9, 16, 9),
                Background = ThemePalette.GlassCardBackground,
                BorderBrush = ThemePalette.GlassCardBorder,
                BorderThickness = new Thickness(1),
                Margin = new Thickness(16),
                Effect = new DropShadowEffect
                {
                    Color = Colors.Black,
                    BlurRadius = 18,
                    ShadowDepth = 4,
                    Opacity = ThemePalette.IsDark ? 0.45 : 0.18
                },
                Child = stack,
                RenderTransform = new TranslateTransform(0, 12)
            };

            var win = new Window
            {
                WindowStyle = WindowStyle.None,
                AllowsTransparency = true,
                Background = Brushes.Transparent,
                Topmost = true,
                ShowInTaskbar = false,
                ShowActivated = false,
                IsHitTestVisible = false,
                SizeToContent = SizeToContent.WidthAndHeight,
                Opacity = 0,
                Content = pill
            };

            win.Loaded += (_, _) =>
            {
                NativeMethods.GetCursorPos(out var pt);
                var screen = Screen.FromPoint(new System.Drawing.Point(pt.X, pt.Y));
                var source = PresentationSource.FromVisual(win);
                var dpiX = source?.CompositionTarget?.TransformToDevice.M11 ?? 1.0;
                var dpiY = source?.CompositionTarget?.TransformToDevice.M22 ?? 1.0;

                var wa = screen.WorkingArea;
                var waLeft = wa.Left / dpiX;
                var waWidth = wa.Width / dpiX;
                var waBottom = wa.Bottom / dpiY;

                win.Left = waLeft + (waWidth - win.ActualWidth) / 2;
                win.Top = waBottom - win.ActualHeight - 88;

                var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
                win.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(200)) { EasingFunction = ease });
                ((TranslateTransform)pill.RenderTransform).BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(12, 0, TimeSpan.FromMilliseconds(220)) { EasingFunction = ease });
            };

            win.Show();
            _window = win;

            var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1650) };
            timer.Tick += (_, _) =>
            {
                timer.Stop();
                if (_window != win) return;
                var fade = new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(220));
                fade.Completed += (_, _) =>
                {
                    try { win.Close(); } catch { }
                    if (_window == win) _window = null;
                };
                win.BeginAnimation(UIElement.OpacityProperty, fade);
                ((TranslateTransform)pill.RenderTransform).BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(0, -8, TimeSpan.FromMilliseconds(220)));
            };
            _hideTimer = timer;
            timer.Start();
        });
    }
}
