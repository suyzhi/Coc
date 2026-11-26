using System.Diagnostics;
using System.Windows.Interop;
using Coc.Platform.Win32;

namespace Coc.Platform.Clipboard;

/// <summary>
/// 监听剪贴板变更事件（Win32 WM_CLIPBOARDUPDATE），记录最近一次被其他应用改写的时间和前台 PID。
/// 终端中的 TUI 程序（Claude Code、vim/tmux 鼠标模式等）选中时自动写入剪贴板，据此免模拟按键取词。
/// </summary>
public sealed class ClipboardWatcher : IDisposable
{
    public static ClipboardWatcher Shared { get; } = new();

    private HwndSource? _source;
    private uint _lastSeq;
    private uint _consumedSeq = uint.MaxValue;
    private DateTimeOffset? _changedAt;
    private int _changedPid;
    private readonly int _ownPid = Environment.ProcessId;

    private ClipboardWatcher()
    {
        _lastSeq = NativeMethods.GetClipboardSequenceNumber();
    }

    public void Start()
    {
        if (_source is not null) return;
        var parameters = new HwndSourceParameters("CocClipboardWatcherWindow")
        {
            Width = 0,
            Height = 0,
            WindowStyle = 0
        };
        _source = new HwndSource(parameters);
        _source.AddHook(WndProc);
        NativeMethods.AddClipboardFormatListener(_source.Handle);
        _lastSeq = NativeMethods.GetClipboardSequenceNumber();
    }

    public void IgnoreOwnWrite()
    {
        _lastSeq = NativeMethods.GetClipboardSequenceNumber();
        _changedAt = null;
    }

    /// <summary>
    /// 剪贴板在 within 内被 pid 对应应用改写过且未被取用时返回其文本（每次改动只取用一次）。
    /// </summary>
    public string? RecentText(int pid, TimeSpan within)
    {
        if (_changedAt is null || _changedPid != pid) return null;
        if (DateTimeOffset.UtcNow - _changedAt.Value > within) return null;

        var seq = NativeMethods.GetClipboardSequenceNumber();
        if (seq == _consumedSeq) return null;

        _consumedSeq = seq;
        return ClipboardService.ReadString();
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == NativeMethods.WM_CLIPBOARDUPDATE)
        {
            var seq = NativeMethods.GetClipboardSequenceNumber();
            if (seq != _lastSeq)
            {
                _lastSeq = seq;
                var fg = NativeMethods.GetForegroundWindow();
                NativeMethods.GetWindowThreadProcessId(fg, out var fgPid);
                if (fgPid == 0 || (int)fgPid == _ownPid)
                {
                    _changedAt = null;
                }
                else
                {
                    _changedAt = DateTimeOffset.UtcNow;
                    _changedPid = (int)fgPid;
                }
            }
        }
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        if (_source is not null)
        {
            NativeMethods.RemoveClipboardFormatListener(_source.Handle);
            _source.RemoveHook(WndProc);
            _source.Dispose();
            _source = null;
        }
    }
}
