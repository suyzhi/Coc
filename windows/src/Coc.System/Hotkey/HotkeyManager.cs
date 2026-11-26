using System.Windows.Interop;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Win32;

namespace Coc.Platform.Hotkey;

/// <summary>
/// 基于 Win32 RegisterHotKey 与隐藏消息窗口的全局热键管理器。
/// </summary>
public sealed class HotkeyManager : IDisposable
{
    public static HotkeyManager Shared { get; } = new();

    private HwndSource? _source;
    private readonly Dictionary<int, HotkeyAction> _idToAction = new();
    private readonly List<HotkeyAction> _failures = [];
    private IReadOnlyDictionary<HotkeyAction, KeyCombo> _lastBindings = new Dictionary<HotkeyAction, KeyCombo>();
    private bool _suspended;
    private int _nextId = 0x4300;

    public event Action<HotkeyAction>? Triggered;
    public IReadOnlyList<HotkeyAction> Failures => _failures;

    private HotkeyManager() { }

    private void EnsureWindow()
    {
        if (_source is not null) return;
        var parameters = new HwndSourceParameters("CocHotkeyMessageWindow")
        {
            Width = 0,
            Height = 0,
            PositionX = 0,
            PositionY = 0,
            WindowStyle = 0
        };
        _source = new HwndSource(parameters);
        _source.AddHook(WndProc);
    }

    public void Reload(IReadOnlyDictionary<HotkeyAction, KeyCombo>? bindings = null)
    {
        _lastBindings = bindings ?? AppSettings.Shared.HotkeyBindings;
        UnregisterAll();
        if (_suspended) return;

        EnsureWindow();
        var hwnd = _source!.Handle;
        foreach (var (action, combo) in _lastBindings)
        {
            var id = ++_nextId;
            var mods = combo.Modifiers | NativeMethods.MOD_NOREPEAT;
            if (NativeMethods.RegisterHotKey(hwnd, id, mods, combo.KeyCode))
            {
                _idToAction[id] = action;
            }
            else
            {
                _failures.Add(action);
            }
        }
    }

    public void Suspend()
    {
        _suspended = true;
        UnregisterAll();
    }

    public void Resume()
    {
        _suspended = false;
        Reload(_lastBindings);
    }

    public void UnregisterAll()
    {
        if (_source is not null)
        {
            foreach (var id in _idToAction.Keys)
            {
                NativeMethods.UnregisterHotKey(_source.Handle, id);
            }
        }
        _idToAction.Clear();
        _failures.Clear();
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == NativeMethods.WM_HOTKEY)
        {
            var id = wParam.ToInt32();
            if (_idToAction.TryGetValue(id, out var action))
            {
                handled = true;
                Triggered?.Invoke(action);
            }
        }
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        UnregisterAll();
        if (_source is not null)
        {
            _source.RemoveHook(WndProc);
            _source.Dispose();
            _source = null;
        }
    }
}
