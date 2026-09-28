using System.Text;
using System.Windows.Interop;
using Coc.Core;

namespace Coc.Platform;

/// <summary>基于 Win32 RegisterHotKey 的全局快捷键（与 macOS 版 Carbon 方案一一对应）。</summary>
public sealed class HotkeyManager : IDisposable
{
    public static HotkeyManager Shared { get; } = new();

    private HwndSource? _sink;
    private readonly Dictionary<int, HotkeyAction> _byId = new();
    private int _nextId = 1;

    public List<HotkeyAction> Failures { get; } = [];
    public event Action<HotkeyAction>? Triggered;

    private HotkeyManager() { }

    public void Init()
    {
        if (_sink is not null) return;
        var p = new HwndSourceParameters("CocHotkeySink")
        {
            Width = 0,
            Height = 0,
            PositionX = 0,
            PositionY = 0,
            WindowStyle = unchecked((int)0x80000000),   // WS_POPUP
            ExtendedWindowStyle = Native.WS_EX_TOOLWINDOW,
        };
        _sink = new HwndSource(p);
        _sink.AddHook(WndProc);
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == Native.WM_HOTKEY)
        {
            var id = wParam.ToInt32();
            if (_byId.TryGetValue(id, out var action))
            {
                handled = true;
                Triggered?.Invoke(action);
            }
        }
        return IntPtr.Zero;
    }

    public void UnregisterAll()
    {
        if (_sink is null) return;
        foreach (var id in _byId.Keys) Native.UnregisterHotKey(_sink.Handle, id);
        _byId.Clear();
    }

    /// <summary>根据设置重新注册全部快捷键。</summary>
    public void Reload()
    {
        if (_sink is null) return;
        UnregisterAll();
        Failures.Clear();
        var taken = new List<KeyCombo>();

        foreach (var action in HotkeyActionInfo.All)
        {
            var combo = AppSettings.Shared.Combo(action);
            if (combo is null) continue;

            // 默认键被别的程序占用时，自动退到备选组合
            var candidates = new List<KeyCombo> { combo };
            var primary = HotkeyActionInfo.DefaultCombo(action);
            if (primary is not null && combo.Equals(primary)) candidates.AddRange(HotkeyActionInfo.Fallbacks(action));

            KeyCombo? registered = null;
            foreach (var candidate in candidates)
            {
                if (taken.Any(t => t.Equals(candidate))) continue;
                var id = _nextId++;
                if (Native.RegisterHotKey(_sink.Handle, id, candidate.Modifiers, candidate.Key))
                {
                    _byId[id] = action;
                    taken.Add(candidate);
                    registered = candidate;
                    break;
                }
                Log.Warn($"快捷键注册失败：{action.Title()} = {candidate.Display}（已被占用，尝试下一个）");
            }

            if (registered is null)
            {
                Failures.Add(action);
                continue;
            }
            if (!registered.Equals(combo))
            {
                Log.Warn($"「{action.Title()}」的默认快捷键 {combo.Display} 已被占用，改用 {registered.Display}");
                AppSettings.Shared.SetCombo(registered, action);
            }
        }
    }

    /// <summary>录制快捷键时暂停，避免已注册的组合被拦截。</summary>
    public void Suspend() => UnregisterAll();

    public void Resume() => Reload();

    public void Dispose()
    {
        UnregisterAll();
        _sink?.Dispose();
        _sink = null;
    }
}

/// <summary>虚拟键码 ↔ 显示名。</summary>
public static class KeyNames
{
    public static string ModifierString(int modifiers)
    {
        var s = new StringBuilder();
        if ((modifiers & HotkeyModifiers.Control) != 0) s.Append("Ctrl+");
        if ((modifiers & HotkeyModifiers.Alt) != 0) s.Append("Alt+");
        if ((modifiers & HotkeyModifiers.Shift) != 0) s.Append("Shift+");
        if ((modifiers & HotkeyModifiers.Win) != 0) s.Append("Win+");
        return s.ToString();
    }

    private static readonly Dictionary<int, string> Special = new()
    {
        [Native_VK.Return] = "Enter", [Native_VK.Tab] = "Tab", [Native_VK.Space] = "Space",
        [Native_VK.Back] = "Backspace", [Native_VK.Escape] = "Esc", [Native_VK.Delete] = "Delete",
        [Native_VK.Left] = "←", [Native_VK.Right] = "→", [Native_VK.Up] = "↑", [Native_VK.Down] = "↓",
        [Native_VK.Home] = "Home", [Native_VK.End] = "End", [Native_VK.PageUp] = "PgUp", [Native_VK.PageDown] = "PgDn",
        [Native_VK.Insert] = "Insert", [Native_VK.OemMinus] = "-", [Native_VK.OemPlus] = "=",
        [Native_VK.OemComma] = ",", [Native_VK.OemPeriod] = ".", [Native_VK.Oem1] = ";", [Native_VK.Oem2] = "/",
        [Native_VK.Oem3] = "`", [Native_VK.Oem4] = "[", [Native_VK.Oem5] = "\\", [Native_VK.Oem6] = "]",
        [Native_VK.Oem7] = "'",
    };

    public static string KeyString(int vk)
    {
        if (Special.TryGetValue(vk, out var s)) return s;
        if (vk is >= 0x70 and <= 0x87) return "F" + (vk - 0x6F);              // F1..F24
        if (vk is >= 0x30 and <= 0x39) return ((char)vk).ToString();          // 0-9
        if (vk is >= 0x41 and <= 0x5A) return ((char)vk).ToString();          // A-Z
        if (vk is >= 0x60 and <= 0x69) return "Num" + (vk - 0x60);
        if (vk is >= 0x6A and <= 0x6F)
            return new[] { "Num*", "Num+", "NumEnter", "Num-", "Num.", "Num/" }[vk - 0x6A];
        if (vk is >= 0xBA and <= 0xC0 || vk is >= 0xDB and <= 0xDE)
        {
            // 通过键盘布局取可打印字符
            var scan = Native.MapVirtualKeyW(vk, 0);
            if (scan != 0)
            {
                var sb = new StringBuilder(32);
                var lParam = (scan << 16);
                if (Native.GetKeyNameTextW(lParam, sb, sb.Capacity) > 0 && sb.Length > 0)
                {
                    var text = sb.ToString().Trim();
                    if (text.Length > 0 && text.Length <= 4) return text;
                }
            }
        }
        return "VK" + vk.ToString("X2");
    }

    public static string Describe(int vk, int modifiers) => ModifierString(modifiers) + KeyString(vk);

    /// <summary>判断这个组合是否适合做全局快捷键（必须有修饰键，或功能键）。</summary>
    public static bool IsAcceptable(int vk, int modifiers)
    {
        var isFunction = vk is >= 0x70 and <= 0x87;
        if (modifiers == 0 && !isFunction) return false;
        if (modifiers == HotkeyModifiers.Shift && !isFunction) return false;
        return true;
    }
}

/// <summary>KeyNames 内部使用的键码常量（与 Core.VK 保持一致，避免命名冲突）。</summary>
internal static class Native_VK
{
    public const int Return = 0x0D, Tab = 0x09, Space = 0x20, Back = 0x08, Escape = 0x1B, Delete = 0x2E;
    public const int Left = 0x25, Right = 0x27, Up = 0x26, Down = 0x28;
    public const int Home = 0x24, End = 0x23, PageUp = 0x21, PageDown = 0x22, Insert = 0x2D;
    public const int OemMinus = 0xBD, OemPlus = 0xBB, OemComma = 0xBC, OemPeriod = 0xBE;
    public const int Oem1 = 0xBA, Oem2 = 0xBF, Oem3 = 0xC0, Oem4 = 0xDB, Oem5 = 0xDC, Oem6 = 0xDD, Oem7 = 0xDE;
}
