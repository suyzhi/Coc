using System.Drawing;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using Coc.Core;
using Coc.Platform;
using WinForms = System.Windows.Forms;

namespace Coc.UI;

/// <summary>矢量图标（路径数据以 20×20 为设计尺寸）。</summary>
public static class IconData
{
    public const string Cursor = "M10,4 V16 M7,4 H13 M7,16 H13";
    public const string Keyboard = "M3,6 H17 V14 H3 Z M5.5,8.6 H6.1 M8,8.6 H8.6 M10.5,8.6 H11.1 M13,8.6 H13.6 M14.5,8.6 H15.1 M6.4,11.6 H13.6";
    public const string Shot = "M3,7 V4 H6.5 M13.5,4 H17 V7 M17,13 V16 H13.5 M6.5,16 H3 V13 M10,7.4 A2.6,2.6 0 1 0 10,12.6 A2.6,2.6 0 1 0 10,7.4";
    public const string TextShot = "M3,7 V4 H6.5 M13.5,4 H17 V7 M17,13 V16 H13.5 M6.5,16 H3 V13 M6.5,9 H13.5 M6.5,12 H11";
    public const string Clipboard = "M7,3.4 H13 V5.8 H7 Z M5,4.6 H4 V17 H16 V4.6 H15 M8,9.5 H12 M8,12.5 H10.6";
    public const string History = "M10,4 A6,6 0 1 0 15.6,7.1 M10,4 V2.2 M10,4 H12 M10,6.6 V10.2 L12.6,11.6";
    public const string Refresh = "M16.4,10 A6.4,6.4 0 1 1 13.9,4.9 M13.9,4.9 V2.4 M13.9,4.9 H16.4";
    public const string Star = "M10,3 L11.9,7.2 L16.4,7.7 L13,10.7 L14,15.2 L10,12.9 L6,15.2 L7,10.7 L3.6,7.7 L8.1,7.2 Z";
    public const string Pin = "M10,2.8 V8 M6.6,8 H13.4 L12,11.6 V17.2 H8 V11.6 L6.6,8 Z";
    public const string Gear = "M10,7.6 A2.4,2.4 0 1 0 10,12.4 A2.4,2.4 0 1 0 10,7.6 M10,2.6 V4.8 M10,15.2 V17.4 M2.6,10 H4.8 M15.2,10 H17.4 M4.8,4.8 L6.3,6.3 M13.7,13.7 L15.2,15.2 M15.2,4.8 L13.7,6.3 M6.3,13.7 L4.8,15.2";
    public const string Close = "M5.4,5.4 L14.6,14.6 M14.6,5.4 L5.4,14.6";
    public const string Copy = "M7.2,7.2 H16 V16 H7.2 Z M4,12.8 V4 H12.8";
    public const string Speak = "M4,7.8 H6.8 L10.6,5 V15 L6.8,12.2 H4 Z M13,8.2 A2.6,2.6 0 0 1 13,11.8";
    public const string ChevronDown = "M6,8.2 L10,12.2 L14,8.2";
    public const string ChevronRight = "M8.2,6 L12.2,10 L8.2,14";
    public const string Check = "M5,10.6 L8.4,14 L15,6.6";
    public const string Plus = "M10,5 V15 M5,10 H15";
    public const string Trash = "M5,6 H15 M7.8,6 V4 H12.2 V6 M6.6,6 L7.5,17 H12.5 L13.4,6 M9,9 V14 M11,9 V14";
    public const string Globe = "M10,3.2 A6.8,6.8 0 1 0 10,16.8 A6.8,6.8 0 1 0 10,3.2 M3.4,10 H16.6 M10,3.2 C12.6,6 12.6,14 10,16.8 M10,3.2 C7.4,6 7.4,14 10,16.8";
    public const string Book = "M4,4 H9.4 V16.4 H4 Z M10.6,4 H16 V16.4 H10.6 Z M4,4 V3 H16 V4";
    public const string Sparkles = "M7.6,3.4 L8.8,6.8 L12.2,8 L8.8,9.2 L7.6,12.6 L6.4,9.2 L3,8 L6.4,6.8 Z M14.6,10.4 L15.4,12.6 L17.6,13.4 L15.4,14.2 L14.6,16.4 L13.8,14.2 L11.6,13.4 L13.8,12.6 Z";
    public const string Asterisk = "M10,4 V16 M5.2,7 L14.8,13 M14.8,7 L5.2,13";
    public const string Search = "M9,3.6 A5.4,5.4 0 1 0 9,14.4 A5.4,5.4 0 1 0 9,3.6 M13.1,13.1 L16.6,16.6";
    public const string Sliders = "M3,6 H17 M7,4.2 V7.8 M3,10 H17 M13,8.2 V11.8 M3,14 H17 M9,12.2 V15.8";
    public const string Swap = "M4,7.4 H15 M12.4,4.8 L15,7.4 L12.4,10 M16,12.6 H5 M7.6,10 L5,12.6 L7.6,15.2";
    public const string Eye = "M2.6,10 C5,6.4 7.6,5 10,5 C12.4,5 15,6.4 17.4,10 C15,13.6 12.4,15 10,15 C7.6,15 5,13.6 2.6,10 Z M10,7.8 A2.2,2.2 0 1 0 10,12.2 A2.2,2.2 0 1 0 10,7.8";
}

public static class Icons
{
    // XAML 里用 {x:Static local:Icons.Pin} 直接引用 Geometry：
    // x:Static 不会做类型转换，返回 string 会被 Path.Data 拒绝，所以这里必须是 Geometry 本体。
    public static readonly Geometry Cursor = Build(IconData.Cursor);
    public static readonly Geometry Keyboard = Build(IconData.Keyboard);
    public static readonly Geometry Shot = Build(IconData.Shot);
    public static readonly Geometry TextShot = Build(IconData.TextShot);
    public static readonly Geometry Clipboard = Build(IconData.Clipboard);
    public static readonly Geometry History = Build(IconData.History);
    public static readonly Geometry Refresh = Build(IconData.Refresh);
    public static readonly Geometry Star = Build(IconData.Star);
    public static readonly Geometry Pin = Build(IconData.Pin);
    public static readonly Geometry Gear = Build(IconData.Gear);
    public static readonly Geometry Close = Build(IconData.Close);
    public static readonly Geometry Copy = Build(IconData.Copy);
    public static readonly Geometry Speak = Build(IconData.Speak);
    public static readonly Geometry ChevronDown = Build(IconData.ChevronDown);
    public static readonly Geometry ChevronRight = Build(IconData.ChevronRight);
    public static readonly Geometry Check = Build(IconData.Check);
    public static readonly Geometry Plus = Build(IconData.Plus);
    public static readonly Geometry Trash = Build(IconData.Trash);
    public static readonly Geometry Globe = Build(IconData.Globe);
    public static readonly Geometry Book = Build(IconData.Book);
    public static readonly Geometry Sparkles = Build(IconData.Sparkles);
    public static readonly Geometry Asterisk = Build(IconData.Asterisk);
    public static readonly Geometry Search = Build(IconData.Search);
    public static readonly Geometry Sliders = Build(IconData.Sliders);
    public static readonly Geometry Swap = Build(IconData.Swap);
    public static readonly Geometry Eye = Build(IconData.Eye);

    private static Geometry Build(string data)
    {
        var g = System.Windows.Media.Geometry.Parse(data);
        g.Freeze();
        return g;
    }

    public static Geometry Geometry(string name)
    {
        var data = name switch
        {
            "cursor" => IconData.Cursor,
            "keyboard" => IconData.Keyboard,
            "shot" => IconData.Shot,
            "textshot" => IconData.TextShot,
            "clipboard" => IconData.Clipboard,
            "history" => IconData.History,
            "refresh" => IconData.Refresh,
            "star" => IconData.Star,
            "pin" => IconData.Pin,
            "gear" => IconData.Gear,
            "close" => IconData.Close,
            "copy" => IconData.Copy,
            "speak" => IconData.Speak,
            "chevron-down" => IconData.ChevronDown,
            "chevron-right" => IconData.ChevronRight,
            "check" => IconData.Check,
            "plus" => IconData.Plus,
            "trash" => IconData.Trash,
            "globe" => IconData.Globe,
            "book" => IconData.Book,
            "sparkles" => IconData.Sparkles,
            "asterisk" => IconData.Asterisk,
            "search" => IconData.Search,
            "sliders" => IconData.Sliders,
            "swap" => IconData.Swap,
            "eye" => IconData.Eye,
            _ => IconData.Globe,
        };
        var g = System.Windows.Media.Geometry.Parse(data);
        g.Freeze();
        return g;
    }

    public static System.Windows.Shapes.Path Make(string name, double size = 16, double thickness = 1.5,
        System.Windows.Media.Brush? stroke = null)
    {
        return new System.Windows.Shapes.Path
        {
            Data = Geometry(name),
            Stretch = Stretch.Uniform,
            Width = size,
            Height = size,
            Stroke = stroke ?? (System.Windows.Media.Brush)Application.Current.Resources["TextBrush"],
            StrokeThickness = thickness,
            StrokeStartLineCap = PenLineCap.Round,
            StrokeEndLineCap = PenLineCap.Round,
            StrokeLineJoin = PenLineJoin.Round,
            SnapsToDevicePixels = true,
        };
    }
}

/// <summary>语言下拉项。</summary>
public sealed class LangOption
{
    public Language Value { get; init; }
    public string Label { get; set; } = "";
    public override string ToString() => Label;
}

public static class LangOptions
{
    public static List<LangOption> Build(string autoLabel = "自动检测")
    {
        var list = new List<LangOption> { new() { Value = Language.Auto, Label = autoLabel } };
        foreach (var l in Lang.Concrete) list.Add(new LangOption { Value = l, Label = l.DisplayName() });
        return list;
    }

    public static void Select(System.Windows.Controls.ComboBox box, Language value)
    {
        if (box.ItemsSource is not List<LangOption> items) return;
        var index = value == Language.Auto ? 0 : 1 + Array.IndexOf(Lang.Concrete, value);
        if (index >= 0 && index < items.Count) box.SelectedIndex = index;
    }

    public static Language ValueOf(System.Windows.Controls.ComboBox box) =>
        box.SelectedItem is LangOption o ? o.Value : Language.Auto;
}

/// <summary>屏幕中下方短暂出现的提示条（对应 macOS 的 Toast）。</summary>
public static class Toast
{
    private static Window? _window;
    private static System.Windows.Threading.DispatcherTimer? _timer;

    public static void Show(string message, string? icon = null)
    {
        var app = Application.Current;
        if (app is null) return;
        app.Dispatcher.Invoke(() => ShowCore(message, icon));
    }

    private static void ShowCore(string message, string? icon)
    {
        Close();

        var panel = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(16, 11, 18, 11) };
        if (icon is not null)
        {
            var p = Icons.Make(icon, 17, 1.6, (System.Windows.Media.Brush)Application.Current.Resources["AccentBrush"]);
            p.VerticalAlignment = VerticalAlignment.Center;
            p.Margin = new Thickness(0, 0, 9, 0);
            panel.Children.Add(p);
        }
        panel.Children.Add(new TextBlock
        {
            Text = message,
            FontSize = 13,
            MaxWidth = 460,
            TextWrapping = TextWrapping.Wrap,
            VerticalAlignment = VerticalAlignment.Center,
            Foreground = (System.Windows.Media.Brush)Application.Current.Resources["TextBrush"],
        });

        var border = new Border
        {
            Background = (System.Windows.Media.Brush)Application.Current.Resources["HudBrush"],
            BorderBrush = (System.Windows.Media.Brush)Application.Current.Resources["HudBorderBrush"],
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12),
            Child = panel,
            Effect = new System.Windows.Media.Effects.DropShadowEffect
            {
                BlurRadius = 22, ShadowDepth = 4, Direction = 270, Opacity = 0.35, Color = Colors.Black,
            },
        };

        var w = new Window
        {
            WindowStyle = WindowStyle.None,
            AllowsTransparency = true,
            Background = System.Windows.Media.Brushes.Transparent,
            ShowInTaskbar = false,
            ShowActivated = false,
            Topmost = true,
            SizeToContent = SizeToContent.WidthAndHeight,
            Content = border,
            Opacity = 0,
            ResizeMode = ResizeMode.NoResize,
        };
        w.Show();
        w.UpdateLayout();
        Native.MakeNonActivating(w);

        // 定位到鼠标所在显示器的中下方
        var cursor = Native.CursorPosition();
        var screen = WinForms.Screen.FromPoint(new System.Drawing.Point(cursor.X, cursor.Y));
        var wa = screen.WorkingArea;
        var size = Native.PhysicalBounds(w);
        var px = wa.Left + (wa.Width - size.Width) / 2;
        var py = wa.Bottom - size.Height - 120;
        Native.MoveWindowPhysical(w, px, py);

        _window = w;
        w.BeginAnimation(Window.OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(180))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        });

        _timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1700) };
        _timer.Tick += (_, _) => Close();
        _timer.Start();
    }

    public static void Close()
    {
        _timer?.Stop();
        _timer = null;
        var w = _window;
        _window = null;
        if (w is null) return;
        try { w.Close(); } catch { }
    }
}
