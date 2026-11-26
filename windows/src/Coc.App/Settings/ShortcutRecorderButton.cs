using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Coc.App.Components;
using Coc.App.Theme;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Hotkey;
using Brushes = System.Windows.Media.Brushes;
using Button = System.Windows.Controls.Button;
using Color = System.Windows.Media.Color;
using Cursors = System.Windows.Input.Cursors;
using KeyEventArgs = System.Windows.Input.KeyEventArgs;

namespace Coc.App.Settings;

/// <summary>交互式全局快捷键录制胶囊（点击录制，Esc 取消，Backspace/Delete 清除）。</summary>
public sealed class ShortcutRecorderButton : Button
{
    private readonly HotkeyAction _action;
    private readonly Border _border;
    private readonly TextBlock _label;
    private bool _recording;

    public ShortcutRecorderButton(HotkeyAction action)
    {
        _action = action;
        Cursor = Cursors.Hand;
        Focusable = true;
        Template = UiControls.CreatePlainButtonTemplate();

        _label = new TextBlock
        {
            FontFamily = UiControls.UiFont,
            FontSize = 12,
            FontWeight = FontWeights.SemiBold,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };

        _border = new Border
        {
            MinWidth = 112,
            Height = 28,
            CornerRadius = new CornerRadius(9),
            Padding = new Thickness(12, 4, 12, 4),
            BorderThickness = new Thickness(1),
            Child = _label
        };

        Content = _border;
        Click += (_, _) => ToggleRecording();
        PreviewKeyDown += OnRecorderKeyDown;
        LostKeyboardFocus += (_, _) => StopRecording();

        RefreshVisual();
    }

    public void RefreshVisual()
    {
        var combo = AppSettings.Shared.ComboFor(_action);
        var failed = HotkeyManager.Shared.Failures.Contains(_action);

        if (_recording)
        {
            _label.Text = "按下快捷键…";
            _label.Foreground = ThemePalette.AccentBrush;
            _border.Background = new SolidColorBrush(Color.FromArgb(0x22, ThemePalette.AccentColor.R, ThemePalette.AccentColor.G, ThemePalette.AccentColor.B));
            _border.BorderBrush = ThemePalette.AccentBrush;
            ToolTip = "请按下组合键（如 Alt+D），按 Esc 取消，按 Backspace 清除";
        }
        else if (failed && combo is not null)
        {
            _label.Text = "⚠ " + combo.Display;
            _label.Foreground = ThemePalette.DangerBrush;
            _border.Background = new SolidColorBrush(Color.FromArgb(0x1C, 0xEF, 0x44, 0x44));
            _border.BorderBrush = ThemePalette.DangerBrush;
            ToolTip = "该快捷键可能已被其他软件占用，请点击重新录制";
        }
        else if (combo is not null)
        {
            _label.Text = combo.Display;
            _label.Foreground = ThemePalette.PrimaryText;
            _border.Background = ThemePalette.SubtleFill;
            _border.BorderBrush = ThemePalette.CardBorder;
            ToolTip = "点击重新录制快捷键";
        }
        else
        {
            _label.Text = "未设置";
            _label.Foreground = ThemePalette.TertiaryText;
            _border.Background = ThemePalette.SubtleFill;
            _border.BorderBrush = ThemePalette.CardBorder;
            ToolTip = "点击设置全局快捷键";
        }
    }

    private void ToggleRecording()
    {
        if (_recording)
        {
            StopRecording();
        }
        else
        {
            _recording = true;
            HotkeyManager.Shared.Suspend();
            Focus();
            Keyboard.Focus(this);
            RefreshVisual();
        }
    }

    private void StopRecording()
    {
        if (!_recording) return;
        _recording = false;
        HotkeyManager.Shared.Resume();
        RefreshVisual();
    }

    private void OnRecorderKeyDown(object sender, KeyEventArgs e)
    {
        if (!_recording) return;
        e.Handled = true;

        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        var vk = (uint)KeyInterop.VirtualKeyFromKey(key);
        if (vk == 0 || KeyNames.IsModifierKey(vk)) return;

        var wpfMods = Keyboard.Modifiers;
        var mods = KeyModifiers.None;
        if (wpfMods.HasFlag(ModifierKeys.Alt)) mods |= KeyModifiers.Alt;
        if (wpfMods.HasFlag(ModifierKeys.Control)) mods |= KeyModifiers.Control;
        if (wpfMods.HasFlag(ModifierKeys.Shift)) mods |= KeyModifiers.Shift;
        if (wpfMods.HasFlag(ModifierKeys.Windows)) mods |= KeyModifiers.Win;

        if (vk == KeyNames.EscapeKeyCode && mods == KeyModifiers.None)
        {
            StopRecording();
            return;
        }

        if (KeyNames.IsDeleteKey(vk) && mods == KeyModifiers.None)
        {
            _recording = false;
            AppSettings.Shared.SetCombo(null, _action);
            HotkeyManager.Shared.Resume();
            RefreshVisual();
            return;
        }

        // 普通按键要求至少带有一个修饰键（F1~F24 允许单独绑定）
        if (mods == KeyModifiers.None && !KeyNames.IsFunctionKey(vk))
        {
            Toast.Show("请配合 Alt / Ctrl / Shift / Win 修饰键录制", "info");
            return;
        }

        var display = KeyNames.FormatCombo(vk, mods);
        var combo = new KeyCombo(vk, mods, display);
        _recording = false;
        AppSettings.Shared.SetCombo(combo, _action);
        HotkeyManager.Shared.Resume();
        RefreshVisual();
    }
}
