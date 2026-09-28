using System.Text;
using System.Windows.Automation;
using Coc.Core;

namespace Coc.Platform;

/// <summary>记录"打开翻译窗口前"的前台窗口，模拟按键时要先把焦点还给它。</summary>
public static class WindowFocus
{
    public static IntPtr Previous { get; private set; } = IntPtr.Zero;

    public static void Remember()
    {
        var h = Native.GetForegroundWindow();
        if (h != IntPtr.Zero && h != GetOwnHandle()) Previous = h;
    }

    private static IntPtr _ownHandle;
    public static void SetOwnHandle(IntPtr h) => _ownHandle = h;
    private static IntPtr GetOwnHandle() => _ownHandle;

    public static void Restore()
    {
        if (Previous == IntPtr.Zero) return;
        try
        {
            Native.ShowWindow(Previous, Native.SW_RESTORE);
            Native.SetForegroundWindow(Previous);
        }
        catch (Exception ex) { Log.Warn("恢复前台窗口失败：" + ex.Message); }
    }
}

public static class SelectionReader
{
    /// <summary>
    /// 获取当前前台应用中选中的文本：先走 UI Automation，失败再模拟 Ctrl+C。
    /// 必须在翻译窗口出现之前调用（此时目标应用仍持有焦点）。
    /// </summary>
    public static async Task<string?> ReadSelectedTextAsync(bool allowCopyFallback)
    {
        var viaUia = await ReadViaAutomationAsync().ConfigureAwait(true);
        if (!string.IsNullOrWhiteSpace(viaUia)) return viaUia;
        if (!allowCopyFallback) return null;
        return await ReadViaCopyAsync().ConfigureAwait(true);
    }

    /// <summary>UI Automation 取选区文本（对应 macOS 的 AXSelectedText）。</summary>
    private static async Task<string?> ReadViaAutomationAsync()
    {
        var task = Task.Run(() =>
        {
            try
            {
                var focused = AutomationElement.FocusedElement;
                if (focused is null) return null;

                if (focused.TryGetCurrentPattern(TextPattern.Pattern, out var pattern) && pattern is TextPattern text)
                {
                    var ranges = text.GetSelection();
                    if (ranges is { Length: > 0 })
                    {
                        var sb = new StringBuilder();
                        foreach (var r in ranges)
                        {
                            var part = r.GetText(4096);
                            if (!string.IsNullOrEmpty(part)) sb.Append(part);
                        }
                        if (sb.Length > 0) return sb.ToString();
                    }
                }
                return null;
            }
            catch (Exception ex)
            {
                Log.Warn("UIA 取词失败：" + ex.Message);
                return null;
            }
        });

        try
        {
            var done = await Task.WhenAny(task, Task.Delay(600)).ConfigureAwait(true);
            return done == task ? await task.ConfigureAwait(true) : null;
        }
        catch { return null; }
    }

    /// <summary>模拟 Ctrl+C 取词，随后恢复剪贴板（对应 macOS 的 ⌘C 兜底）。</summary>
    private static async Task<string?> ReadViaCopyAsync()
    {
        var snapshot = new ClipboardSnapshot();
        var before = Clipboards.Sequence;
        Native.SendKeyCombo(VK.C);

        string? text = null;
        for (var i = 0; i < 25; i++)
        {
            await Task.Delay(20).ConfigureAwait(true);
            if (Clipboards.Sequence != before)
            {
                await Task.Delay(20).ConfigureAwait(true);
                text = Clipboards.GetText();
                break;
            }
        }
        if (Clipboards.Sequence != before) snapshot.Restore();
        return text;
    }

    /// <summary>用给定文本替换当前选中内容（写剪贴板 → Ctrl+V → 恢复剪贴板）。</summary>
    public static async Task ReplaceSelectionAsync(string text)
    {
        var snapshot = new ClipboardSnapshot();
        Clipboards.SetText(text);
        WindowFocus.Restore();
        await Task.Delay(120).ConfigureAwait(true);
        Native.SendKeyCombo(VK.V);
        await Task.Delay(350).ConfigureAwait(true);
        snapshot.Restore();
    }

    /// <summary>Ctrl+C 到剪贴板并读取（截图 OCR 静默复制用）。</summary>
    public static void CopyToClipboard(string text) => Clipboards.SetText(text);
}
