using Coc.Platform.Clipboard;
using Coc.Platform.Hotkey;
using Coc.Platform.Win32;

namespace Coc.Platform.Selection;

/// <summary>
/// Windows 多级划词取词协调器：
/// 1. 本应用窗口内选中文本
/// 2. Windows UI Automation (TextPattern) + Win32 Edit 选区（零剪贴板污染）
/// 3. 终端 TUI（Claude Code / vim / tmux）最近 60 秒自动写入剪贴板的文本
/// 4. 模拟 Ctrl+C 兜底（自动快照并恢复剪贴板）
/// </summary>
public static class SelectionReader
{
    /// <summary>由 UI 层注入，用于读取 Coc 自身窗口中的选中文本。</summary>
    public static Func<string?>? OwnSelectionProvider { get; set; }

    private static bool IsBlank(string? s) => string.IsNullOrWhiteSpace(s);

    public static async Task<string?> SelectedTextAsync(bool allowCopyFallback)
    {
        var fgHwnd = NativeMethods.GetForegroundWindow();
        NativeMethods.GetWindowThreadProcessId(fgHwnd, out var fgPidU);
        var fgPid = (int)fgPidU;
        var ownPid = Environment.ProcessId;
        var procName = fgPid > 0 ? AppInspector.GetProcessName(fgPid) : null;
        var trace = new List<string> { $"app={procName ?? "?"}({fgPid})" };

        try
        {
            // 1. 本应用内部选区
            if (fgPid == ownPid)
            {
                var own = OwnSelectionProvider?.Invoke();
                if (!IsBlank(own))
                {
                    trace.Add($"→own({own!.Length})");
                    return own;
                }
            }

            // 2. UI Automation / Win32 Edit 选区
            if (fgPid != ownPid)
            {
                var uia = await UiaSelectionReader.ReadAsync(fgHwnd, trace).ConfigureAwait(true);
                if (!IsBlank(uia))
                {
                    trace.Add($"→uia({uia!.Length})");
                    return uia;
                }
            }

            // 3. 终端 TUI 剪贴板监听（60 秒内单次消费）
            if (fgPid != ownPid && AppInspector.IsTerminalProcessName(procName))
            {
                var termText = ClipboardWatcher.Shared.RecentText(fgPid, TimeSpan.FromSeconds(60));
                if (!IsBlank(termText))
                {
                    trace.Add($"→terminal-clipboard({termText!.Length})");
                    return termText;
                }
            }

            if (!allowCopyFallback)
            {
                trace.Add("→none(copy-off)");
                return null;
            }

            // 4. 模拟 Ctrl+C + 剪贴板快照恢复
            var copied = await ReadViaCopyAsync(timeoutMs: 450).ConfigureAwait(true);
            if (!IsBlank(copied))
            {
                trace.Add($"→ctrlC({copied!.Length})");
                return copied;
            }

            trace.Add("→none");
            return null;
        }
        finally
        {
            SelectionLog.Write(string.Join(" ", trace));
        }
    }

    public static async Task<string?> ReadViaCopyAsync(int timeoutMs = 450)
    {
        var snapshot = new ClipboardSnapshot();
        var beforeSeq = NativeMethods.GetClipboardSequenceNumber();

        await KeySimulator.CopyAsync().ConfigureAwait(true);

        string? result = null;
        var changed = false;
        var steps = Math.Max(1, timeoutMs / 20);
        for (var i = 0; i < steps; i++)
        {
            await Task.Delay(20).ConfigureAwait(true);
            if (NativeMethods.GetClipboardSequenceNumber() != beforeSeq)
            {
                changed = true;
                await Task.Delay(15).ConfigureAwait(true);
                result = ClipboardService.ReadString();
                break;
            }
        }

        if (changed)
        {
            snapshot.Restore();
        }
        return result;
    }

    /// <summary>用译文直接替换当前选中的可编辑文本（写剪贴板 → Ctrl+V → 恢复剪贴板）。</summary>
    public static async Task ReplaceSelectionAsync(string text)
    {
        var snapshot = new ClipboardSnapshot();
        ClipboardService.Copy(text);
        await KeySimulator.PasteAsync().ConfigureAwait(true);
        await Task.Delay(350).ConfigureAwait(true);
        snapshot.Restore();
    }
}
