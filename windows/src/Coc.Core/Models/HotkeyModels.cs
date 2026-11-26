using System.Text.Json.Serialization;

namespace Coc.Core.Models;

/// <summary>Win32 修饰键掩码（与 RegisterHotKey MOD_* 一致）。</summary>
[Flags]
public enum KeyModifiers : uint
{
    None = 0x0000,
    Alt = 0x0001,
    Control = 0x0002,
    Shift = 0x0004,
    Win = 0x0008
}

public sealed class KeyCombo : IEquatable<KeyCombo>
{
    /// <summary>Win32 Virtual-Key 键码（如 'D' = 0x44）。</summary>
    [JsonPropertyName("keyCode")]
    public uint KeyCode { get; set; }

    /// <summary>Win32 RegisterHotKey 修饰键掩码（Alt=1, Ctrl=2, Shift=4, Win=8）。</summary>
    [JsonPropertyName("modifiers")]
    public uint Modifiers { get; set; }

    [JsonPropertyName("display")]
    public string Display { get; set; } = "";

    public KeyCombo() { }

    public KeyCombo(uint keyCode, uint modifiers, string display)
    {
        KeyCode = keyCode;
        Modifiers = modifiers;
        Display = display;
    }

    public KeyCombo(uint keyCode, KeyModifiers modifiers, string display)
        : this(keyCode, (uint)modifiers, display) { }

    public bool Equals(KeyCombo? other) =>
        other is not null && KeyCode == other.KeyCode && Modifiers == other.Modifiers && Display == other.Display;

    public override bool Equals(object? obj) => Equals(obj as KeyCombo);
    public override int GetHashCode() => HashCode.Combine(KeyCode, Modifiers, Display);
}

public enum HotkeyAction
{
    Selection,
    Input,
    Screenshot,
    Clipboard,
    Ocr,
    Replace
}

public static class HotkeyActionExtensions
{
    public static readonly IReadOnlyList<HotkeyAction> All = Enum.GetValues<HotkeyAction>();

    public static string ToRawValue(this HotkeyAction action) => action switch
    {
        HotkeyAction.Selection => "selection",
        HotkeyAction.Input => "input",
        HotkeyAction.Screenshot => "screenshot",
        HotkeyAction.Clipboard => "clipboard",
        HotkeyAction.Ocr => "ocr",
        HotkeyAction.Replace => "replace",
        _ => "selection"
    };

    public static HotkeyAction? FromRawValue(string? value) => value?.ToLowerInvariant() switch
    {
        "selection" => HotkeyAction.Selection,
        "input" => HotkeyAction.Input,
        "screenshot" => HotkeyAction.Screenshot,
        "clipboard" => HotkeyAction.Clipboard,
        "ocr" => HotkeyAction.Ocr,
        "replace" => HotkeyAction.Replace,
        _ => null
    };

    public static string Title(this HotkeyAction action) => action switch
    {
        HotkeyAction.Selection => "划词翻译",
        HotkeyAction.Input => "输入翻译",
        HotkeyAction.Screenshot => "截图翻译",
        HotkeyAction.Clipboard => "剪贴板翻译",
        HotkeyAction.Ocr => "截图 OCR（静默复制文字）",
        HotkeyAction.Replace => "划词替换（静默翻译并替换）",
        _ => ""
    };

    public static string Detail(this HotkeyAction action) => action switch
    {
        HotkeyAction.Selection => "选中任意文本后按下，弹出翻译窗口",
        HotkeyAction.Input => "打开窗口手动输入文本翻译",
        HotkeyAction.Screenshot => "框选屏幕区域，识别文字后翻译",
        HotkeyAction.Clipboard => "翻译当前剪贴板中的文本",
        HotkeyAction.Ocr => "框选屏幕区域，识别出的文字直接复制到剪贴板",
        HotkeyAction.Replace => "在可编辑区域选中文本，用第一个服务的译文替换原文",
        _ => ""
    };

    public static KeyCombo? DefaultCombo(this HotkeyAction action) => action switch
    {
        HotkeyAction.Selection => new KeyCombo(0x44, KeyModifiers.Alt, "Alt+D"),
        HotkeyAction.Input => new KeyCombo(0x41, KeyModifiers.Alt, "Alt+A"),
        HotkeyAction.Screenshot => new KeyCombo(0x53, KeyModifiers.Alt, "Alt+S"),
        HotkeyAction.Clipboard => new KeyCombo(0x56, KeyModifiers.Alt, "Alt+V"),
        HotkeyAction.Ocr => new KeyCombo(0x53, KeyModifiers.Alt | KeyModifiers.Shift, "Alt+Shift+S"),
        HotkeyAction.Replace => null,
        _ => null
    };
}
