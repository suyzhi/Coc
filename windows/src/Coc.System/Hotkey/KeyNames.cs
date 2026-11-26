using Coc.Core.Models;
using Coc.Platform.Win32;

namespace Coc.Platform.Hotkey;

/// <summary>Win32 虚拟键码与可读快捷键字符串格式化。</summary>
public static class KeyNames
{
    public const uint EscapeKeyCode = NativeMethods.VK_ESCAPE;
    public const uint TabKeyCode = NativeMethods.VK_TAB;
    public static readonly IReadOnlyList<uint> DeleteKeyCodes = [NativeMethods.VK_BACK, NativeMethods.VK_DELETE];

    private static readonly Dictionary<uint, string> SpecialNames = new()
    {
        [0x08] = "Backspace",
        [0x09] = "Tab",
        [0x0D] = "Enter",
        [0x1B] = "Esc",
        [0x20] = "Space",
        [0x21] = "PageUp",
        [0x22] = "PageDown",
        [0x23] = "End",
        [0x24] = "Home",
        [0x25] = "Left",
        [0x26] = "Up",
        [0x27] = "Right",
        [0x28] = "Down",
        [0x2C] = "PrtSc",
        [0x2D] = "Insert",
        [0x2E] = "Delete",
        [0xBA] = ";",
        [0xBB] = "=",
        [0xBC] = ",",
        [0xBD] = "-",
        [0xBE] = ".",
        [0xBF] = "/",
        [0xC0] = "`",
        [0xDB] = "[",
        [0xDC] = "\\",
        [0xDD] = "]",
        [0xDE] = "'"
    };

    public static bool IsModifierKey(uint vk) => vk is
        0x10 or 0x11 or 0x12 or 0x5B or 0x5C or
        0xA0 or 0xA1 or 0xA2 or 0xA3 or 0xA4 or 0xA5;

    public static bool IsFunctionKey(uint vk) => vk >= 0x70 && vk <= 0x87;

    public static bool IsDeleteKey(uint vk) => vk is NativeMethods.VK_BACK or NativeMethods.VK_DELETE;

    public static string ModifierString(KeyModifiers mods)
    {
        var parts = new List<string>(4);
        if (mods.HasFlag(KeyModifiers.Control)) parts.Add("Ctrl");
        if (mods.HasFlag(KeyModifiers.Alt)) parts.Add("Alt");
        if (mods.HasFlag(KeyModifiers.Shift)) parts.Add("Shift");
        if (mods.HasFlag(KeyModifiers.Win)) parts.Add("Win");
        return string.Join("+", parts);
    }

    public static string KeyName(uint vk)
    {
        if (vk >= 0x41 && vk <= 0x5A) return ((char)vk).ToString();
        if (vk >= 0x30 && vk <= 0x39) return ((char)vk).ToString();
        if (vk >= 0x70 && vk <= 0x87) return $"F{vk - 0x6F}";
        if (vk >= 0x60 && vk <= 0x69) return $"Num{vk - 0x60}";
        if (SpecialNames.TryGetValue(vk, out var name)) return name;
        return $"VK_{vk:X2}";
    }

    public static string FormatCombo(uint vk, KeyModifiers mods)
    {
        var modStr = ModifierString(mods);
        var keyStr = KeyName(vk);
        return string.IsNullOrEmpty(modStr) ? keyStr : $"{modStr}+{keyStr}";
    }
}
