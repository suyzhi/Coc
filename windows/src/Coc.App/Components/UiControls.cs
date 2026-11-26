using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using Coc.App.Theme;
using Coc.Core.Models;

namespace Coc.App.Components;

/// <summary>跨页面复用的原生现代 WPF 控件构建器（毛玻璃胶囊、开关、服务徽章、光学分割线、卡片与键帽）。</summary>
public static class UiControls
{
    public static readonly FontFamily UiFont = new("Segoe UI Variable Text, Microsoft YaHei UI, Segoe UI");
    public static readonly FontFamily MonoFont = new("Cascadia Mono, Consolas, Courier New");

    public static Border OpticalHairline() => new()
    {
        Height = 1,
        Background = ThemePalette.HairlineBrush,
        SnapsToDevicePixels = true
    };

    public static Border GlassKeycap(string text) => new()
    {
        CornerRadius = new CornerRadius(5),
        Padding = new Thickness(5.5, 1.5, 5.5, 1.5),
        Background = ThemePalette.KeycapFill,
        BorderBrush = ThemePalette.KeycapBorder,
        BorderThickness = new Thickness(0.75),
        VerticalAlignment = VerticalAlignment.Center,
        Child = new TextBlock
        {
            Text = text,
            FontSize = 10,
            FontWeight = FontWeights.Medium,
            FontFamily = UiFont,
            Foreground = ThemePalette.SecondaryText
        }
    };

    public static Ellipse ServiceDot(ServiceType type, double size = 7.5) => new()
    {
        Width = size,
        Height = size,
        Fill = ThemePalette.ServiceGradient(type),
        VerticalAlignment = VerticalAlignment.Center
    };

    public static Border ServiceBadge(ServiceType type, double size = 26) => new()
    {
        Width = size,
        Height = size,
        CornerRadius = new CornerRadius(size * 0.28),
        Background = ThemePalette.ServiceGradient(type),
        VerticalAlignment = VerticalAlignment.Center,
        Child = new TextBlock
        {
            Text = ThemePalette.ServiceGlyph(type),
            FontSize = size * 0.48,
            FontWeight = FontWeights.Bold,
            Foreground = Brushes.White,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        }
    };

    public static Border ActionIconBadge(string glyph, Color tint, double size = 26) => new()
    {
        Width = size,
        Height = size,
        CornerRadius = new CornerRadius(7),
        Background = new SolidColorBrush(Color.FromArgb(ThemePalette.IsDark ? (byte)0x38 : (byte)0x24, tint.R, tint.G, tint.B)),
        VerticalAlignment = VerticalAlignment.Center,
        Child = new TextBlock
        {
            Text = glyph,
            FontSize = size * 0.48,
            FontWeight = FontWeights.SemiBold,
            Foreground = new SolidColorBrush(tint),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        }
    };

    public static Button PillButton(
        object content,
        Action onClick,
        string? tooltip = null,
        bool prominent = false,
        bool destructive = false,
        Thickness? padding = null,
        double cornerRadius = 13)
    {
        var border = new Border
        {
            CornerRadius = new CornerRadius(cornerRadius),
            Padding = padding ?? new Thickness(11, 5.5, 11, 5.5),
            Background = prominent
                ? ThemePalette.AccentGradient
                : destructive
                    ? new SolidColorBrush(Color.FromArgb(0x1E, 0xEF, 0x44, 0x44))
                    : ThemePalette.SubtleFill,
            BorderBrush = prominent
                ? Brushes.Transparent
                : destructive
                    ? new SolidColorBrush(Color.FromArgb(0x44, 0xEF, 0x44, 0x44))
                    : ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.8)
        };

        if (content is string text)
        {
            border.Child = new TextBlock
            {
                Text = text,
                FontSize = 12,
                FontWeight = prominent ? FontWeights.SemiBold : FontWeights.Medium,
                FontFamily = UiFont,
                Foreground = prominent
                    ? Brushes.White
                    : destructive
                        ? ThemePalette.DangerBrush
                        : ThemePalette.PrimaryText,
                VerticalAlignment = VerticalAlignment.Center
            };
        }
        else if (content is UIElement el)
        {
            border.Child = el;
        }

        var btn = new Button
        {
            Content = border,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Cursor = Cursors.Hand,
            ToolTip = tooltip,
            Template = CreatePlainButtonTemplate()
        };

        var normalBg = border.Background;
        btn.MouseEnter += (_, _) =>
        {
            if (!prominent)
                border.Background = destructive
                    ? new SolidColorBrush(Color.FromArgb(0x30, 0xEF, 0x44, 0x44))
                    : ThemePalette.HoverFill;
            else
                border.Opacity = 0.92;
        };
        btn.MouseLeave += (_, _) =>
        {
            border.Background = normalBg;
            border.Opacity = 1.0;
        };
        btn.Click += (_, _) => onClick();
        return btn;
    }

    public static Button IconButton(
        string glyph,
        Action onClick,
        string? tooltip = null,
        bool active = false,
        Brush? activeTint = null,
        double size = 28,
        double fontSize = 12.5)
    {
        var tint = activeTint ?? ThemePalette.AccentBrush;
        var text = new TextBlock
        {
            Text = glyph,
            FontSize = fontSize,
            FontWeight = FontWeights.SemiBold,
            Foreground = active ? tint : ThemePalette.SecondaryText,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };

        var bg = active
            ? new SolidColorBrush(Color.FromArgb(0x28, ((SolidColorBrush)tint).Color.R, ((SolidColorBrush)tint).Color.G, ((SolidColorBrush)tint).Color.B))
            : Brushes.Transparent;

        var border = new Border
        {
            Width = size,
            Height = size,
            CornerRadius = new CornerRadius(size / 2),
            Background = bg,
            Child = text
        };

        var btn = new Button
        {
            Content = border,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Cursor = Cursors.Hand,
            ToolTip = tooltip,
            Template = CreatePlainButtonTemplate()
        };

        btn.MouseEnter += (_, _) =>
        {
            border.Background = active ? bg : ThemePalette.HoverFill;
            if (!active) text.Foreground = ThemePalette.PrimaryText;
        };
        btn.MouseLeave += (_, _) =>
        {
            border.Background = bg;
            if (!active) text.Foreground = ThemePalette.SecondaryText;
        };
        btn.Click += (_, _) => onClick();
        return btn;
    }

    public static ToggleButton ToggleSwitch(bool initial, Action<bool> onChanged)
    {
        var toggle = new ToggleButton
        {
            IsChecked = initial,
            Width = 38,
            Height = 21,
            Cursor = Cursors.Hand,
            VerticalAlignment = VerticalAlignment.Center,
            Template = CreateSwitchTemplate()
        };
        toggle.Checked += (_, _) => onChanged(true);
        toggle.Unchecked += (_, _) => onChanged(false);
        return toggle;
    }

    public static Border SettingsCard(string? title, UIElement content, string? footer = null)
    {
        var outer = new StackPanel();
        if (!string.IsNullOrEmpty(title))
        {
            outer.Children.Add(new TextBlock
            {
                Text = title,
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                FontFamily = UiFont,
                Foreground = ThemePalette.SecondaryText,
                Margin = new Thickness(4, 0, 0, 7)
            });
        }

        outer.Children.Add(new Border
        {
            Background = ThemePalette.CardSurface,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12),
            Child = content
        });

        if (!string.IsNullOrEmpty(footer))
        {
            outer.Children.Add(new TextBlock
            {
                Text = footer,
                FontSize = 11.5,
                FontFamily = UiFont,
                Foreground = ThemePalette.TertiaryText,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(4, 6, 4, 0)
            });
        }

        return new Border { Child = outer, Margin = new Thickness(0, 0, 0, 16) };
    }

    public static Grid SettingsRow(string title, UIElement control, string? detail = null, UIElement? leading = null)
    {
        var grid = new Grid { Margin = new Thickness(14, 10, 14, 10) };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        if (leading is not null)
        {
            if (leading is FrameworkElement fe) fe.Margin = new Thickness(0, 0, 10, 0);
            Grid.SetColumn(leading, 0);
            grid.Children.Add(leading);
        }

        var textPanel = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 14, 0) };
        textPanel.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 13,
            FontWeight = FontWeights.Medium,
            FontFamily = UiFont,
            Foreground = ThemePalette.PrimaryText
        });
        if (!string.IsNullOrEmpty(detail))
        {
            textPanel.Children.Add(new TextBlock
            {
                Text = detail,
                FontSize = 11.5,
                FontFamily = UiFont,
                Foreground = ThemePalette.SecondaryText,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 2, 0, 0)
            });
        }

        Grid.SetColumn(textPanel, 1);
        grid.Children.Add(textPanel);

        if (control is FrameworkElement ctrlFe) ctrlFe.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(control, 2);
        grid.Children.Add(control);
        return grid;
    }

    public static StackPanel SettingsPageHeader(string title, string subtitle)
    {
        var panel = new StackPanel { Margin = new Thickness(0, 0, 0, 18) };
        panel.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 21,
            FontWeight = FontWeights.Bold,
            FontFamily = UiFont,
            Foreground = ThemePalette.PrimaryText
        });
        panel.Children.Add(new TextBlock
        {
            Text = subtitle,
            FontSize = 12.5,
            FontFamily = UiFont,
            Foreground = ThemePalette.SecondaryText,
            Margin = new Thickness(0, 3, 0, 0)
        });
        return panel;
    }

    public static TextBox StyledTextBox(string text, string placeholder = "", double width = double.NaN, bool multiline = false, bool mono = false)
    {
        var tb = new TextBox
        {
            Text = text,
            FontFamily = mono ? MonoFont : UiFont,
            FontSize = mono ? 12 : 12.5,
            Foreground = ThemePalette.PrimaryText,
            CaretBrush = ThemePalette.AccentBrush,
            Background = ThemePalette.SubtleFill,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(1),
            Padding = new Thickness(8, 5, 8, 5),
            VerticalContentAlignment = multiline ? VerticalAlignment.Top : VerticalAlignment.Center,
            AcceptsReturn = multiline,
            TextWrapping = multiline ? TextWrapping.Wrap : TextWrapping.NoWrap,
            VerticalScrollBarVisibility = multiline ? ScrollBarVisibility.Auto : ScrollBarVisibility.Hidden,
            ToolTip = string.IsNullOrEmpty(placeholder) ? null : placeholder
        };
        if (!double.IsNaN(width)) tb.Width = width;
        return tb;
    }

    public static ControlTemplate CreatePlainButtonTemplate()
    {
        var template = new ControlTemplate(typeof(Button));
        var presenter = new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Stretch);
        presenter.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Stretch);
        template.VisualTree = presenter;
        return template;
    }

    private static ControlTemplate CreateSwitchTemplate()
    {
        var template = new ControlTemplate(typeof(ToggleButton));

        var track = new FrameworkElementFactory(typeof(Border));
        track.Name = "Track";
        track.SetValue(Border.CornerRadiusProperty, new CornerRadius(10.5));
        track.SetValue(Border.BackgroundProperty, ThemePalette.HoverFill);
        track.SetValue(Border.BorderBrushProperty, ThemePalette.CardBorder);
        track.SetValue(Border.BorderThicknessProperty, new Thickness(0.8));

        var thumb = new FrameworkElementFactory(typeof(Border));
        thumb.Name = "Thumb";
        thumb.SetValue(FrameworkElement.WidthProperty, 15.0);
        thumb.SetValue(FrameworkElement.HeightProperty, 15.0);
        thumb.SetValue(Border.CornerRadiusProperty, new CornerRadius(7.5));
        thumb.SetValue(Border.BackgroundProperty, Brushes.White);
        thumb.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Left);
        thumb.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        thumb.SetValue(FrameworkElement.MarginProperty, new Thickness(2.5, 0, 2.5, 0));

        track.AppendChild(thumb);
        template.VisualTree = track;

        var checkedTrigger = new Trigger { Property = ToggleButton.IsCheckedProperty, Value = true };
        checkedTrigger.Setters.Add(new Setter(Border.BackgroundProperty, ThemePalette.AccentBrush, "Track"));
        checkedTrigger.Setters.Add(new Setter(Border.BorderBrushProperty, ThemePalette.AccentBrush, "Track"));
        checkedTrigger.Setters.Add(new Setter(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Right, "Thumb"));
        template.Triggers.Add(checkedTrigger);

        return template;
    }
}
