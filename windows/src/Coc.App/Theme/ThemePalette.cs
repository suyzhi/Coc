using System.Windows;
using System.Windows.Media;
using Coc.Core.Models;
using Coc.Platform.System;

namespace Coc.App.Theme;

/// <summary>
/// 统一视觉设计系统（自动适配 Windows 浅色/深色主题，还原 Coc 液态玻璃卡片质感与服务品牌色）。
/// </summary>
public static class ThemePalette
{
    public static bool IsDark => WindowsTheme.IsDarkMode;

    public static Color AccentColor => Color.FromRgb(0x5C, 0x6B, 0xFA);
    public static Color AccentSecondaryColor => Color.FromRgb(0x9E, 0x54, 0xED);

    public static SolidColorBrush AccentBrush => Freeze(new SolidColorBrush(AccentColor));
    public static SolidColorBrush DangerBrush => Freeze(new SolidColorBrush(Color.FromRgb(0xEF, 0x44, 0x44)));
    public static SolidColorBrush SuccessBrush => Freeze(new SolidColorBrush(Color.FromRgb(0x22, 0xC5, 0x5E)));
    public static SolidColorBrush WarningBrush => Freeze(new SolidColorBrush(Color.FromRgb(0xF5, 0x9E, 0x0B)));
    public static SolidColorBrush GoldBrush => Freeze(new SolidColorBrush(Color.FromRgb(0xEA, 0xB3, 0x08)));

    public static SolidColorBrush PrimaryText => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0xF4, 0xF4, 0xF6) : Color.FromRgb(0x18, 0x18, 0x1B)));
    public static SolidColorBrush SecondaryText => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0xA1, 0xA1, 0xAA) : Color.FromRgb(0x63, 0x63, 0x6E)));
    public static SolidColorBrush TertiaryText => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0x71, 0x71, 0x7A) : Color.FromRgb(0x94, 0x94, 0xA0)));

    public static Brush GlassCardBackground => Freeze(new LinearGradientBrush(
        IsDark ? Color.FromArgb(0xF0, 0x1B, 0x1C, 0x22) : Color.FromArgb(0xF2, 0xFC, 0xFC, 0xFE),
        IsDark ? Color.FromArgb(0xEB, 0x14, 0x15, 0x1A) : Color.FromArgb(0xEC, 0xF4, 0xF5, 0xFA),
        90));

    public static Brush GlassCardBorder => Freeze(new LinearGradientBrush(
        IsDark ? Color.FromArgb(0x48, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0xCC, 0xFF, 0xFF, 0xFF),
        IsDark ? Color.FromArgb(0x18, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x24, 0x00, 0x00, 0x00),
        90));

    public static SolidColorBrush WindowBackground => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0x16, 0x17, 0x1C) : Color.FromRgb(0xF5, 0xF6, 0xFA)));
    public static SolidColorBrush SidebarBackground => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0x1D, 0x1E, 0x25) : Color.FromRgb(0xEC, 0xEE, 0xF5)));
    public static SolidColorBrush CardSurface => Freeze(new SolidColorBrush(IsDark ? Color.FromRgb(0x22, 0x23, 0x2B) : Color.FromRgb(0xFF, 0xFF, 0xFF)));
    public static SolidColorBrush CardBorder => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x24, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x16, 0x00, 0x00, 0x00)));
    public static SolidColorBrush SubtleFill => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x14, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x0D, 0x00, 0x00, 0x00)));
    public static SolidColorBrush HoverFill => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x22, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x16, 0x00, 0x00, 0x00)));
    public static SolidColorBrush PillTrackFill => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x16, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x0F, 0x00, 0x00, 0x00)));
    public static SolidColorBrush ActivePillFill => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x2C, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0xE8, 0xFF, 0xFF, 0xFF)));
    public static SolidColorBrush CodeBackground => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x22, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x10, 0x00, 0x00, 0x00)));
    public static SolidColorBrush KeycapFill => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x20, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x12, 0x00, 0x00, 0x00)));
    public static SolidColorBrush KeycapBorder => Freeze(new SolidColorBrush(IsDark ? Color.FromArgb(0x32, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x1E, 0x00, 0x00, 0x00)));

    public static Brush HairlineBrush
    {
        get
        {
            var mid = IsDark ? Color.FromArgb(0x28, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x1C, 0x00, 0x00, 0x00);
            var edge = IsDark ? Color.FromArgb(0x04, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x04, 0x00, 0x00, 0x00);
            var g = new LinearGradientBrush { StartPoint = new Point(0, 0.5), EndPoint = new Point(1, 0.5) };
            g.GradientStops.Add(new GradientStop(edge, 0));
            g.GradientStops.Add(new GradientStop(mid, 0.25));
            g.GradientStops.Add(new GradientStop(mid, 0.75));
            g.GradientStops.Add(new GradientStop(edge, 1));
            return Freeze(g);
        }
    }

    public static (Color Start, Color End) ServiceColors(ServiceType type) => type switch
    {
        ServiceType.Google => (Color.FromRgb(0x42, 0x85, 0xF4), Color.FromRgb(0x34, 0xA8, 0x53)),
        ServiceType.Bing => (Color.FromRgb(0x00, 0x78, 0xD4), Color.FromRgb(0x00, 0xB4, 0xD8)),
        ServiceType.Apple => (Color.FromRgb(0x73, 0x73, 0x73), Color.FromRgb(0x40, 0x40, 0x40)),
        ServiceType.DeepL => (Color.FromRgb(0x0F, 0x2B, 0x54), Color.FromRgb(0x33, 0x66, 0xB3)),
        ServiceType.OpenAI => (Color.FromRgb(0x73, 0x5C, 0xFA), Color.FromRgb(0xC7, 0x59, 0xE6)),
        ServiceType.Claude => (Color.FromRgb(0xD9, 0x78, 0x57), Color.FromRgb(0xED, 0x9E, 0x66)),
        _ => (AccentColor, AccentSecondaryColor)
    };

    public static Brush ServiceGradient(ServiceType type)
    {
        var (s, e) = ServiceColors(type);
        return Freeze(new LinearGradientBrush(s, e, new Point(0, 0), new Point(1, 1)));
    }

    public static string ServiceGlyph(ServiceType type) => type switch
    {
        ServiceType.Google => "G",
        ServiceType.Bing => "B",
        ServiceType.Apple => "A",
        ServiceType.DeepL => "D",
        ServiceType.OpenAI => "✦",
        ServiceType.Claude => "✴",
        _ => "译"
    };

    public static Color ActionTint(HotkeyAction action) => action switch
    {
        HotkeyAction.Selection => Color.FromRgb(0x47, 0x8A, 0xFA),
        HotkeyAction.Input => Color.FromRgb(0x8A, 0x5C, 0xF5),
        HotkeyAction.Screenshot => Color.FromRgb(0xF2, 0x85, 0x33),
        HotkeyAction.Clipboard => Color.FromRgb(0x33, 0xB8, 0x8F),
        HotkeyAction.Ocr => Color.FromRgb(0xE0, 0x5C, 0x94),
        HotkeyAction.Replace => Color.FromRgb(0x38, 0xAD, 0xE0),
        _ => AccentColor
    };

    public static Brush AccentGradient => Freeze(new LinearGradientBrush(AccentColor, AccentSecondaryColor, new Point(0, 0), new Point(1, 1)));

    public static T Freeze<T>(T freezable) where T : Freezable
    {
        if (freezable.CanFreeze && !freezable.IsFrozen) freezable.Freeze();
        return freezable;
    }
}
