using System.Text;
using System.Windows.Automation;
using Coc.Platform.Win32;

namespace Coc.Platform.Selection;

/// <summary>
/// 基于 Windows UI Automation (TextPattern) 与经典 Win32 Edit 控件消息的零剪贴板取词器。
/// </summary>
public static class UiaSelectionReader
{
    public static async Task<string?> ReadAsync(IntPtr foregroundHwnd, List<string> trace, int timeoutMs = 260)
    {
        var task = Task.Run(() => ReadCore(foregroundHwnd, trace));
        var completed = await Task.WhenAny(task, Task.Delay(timeoutMs)).ConfigureAwait(false);
        if (completed != task)
        {
            trace.Add("uia-timeout");
            return null;
        }
        return await task.ConfigureAwait(false);
    }

    private static string? ReadCore(IntPtr foregroundHwnd, List<string> trace)
    {
        try
        {
            var focused = AutomationElement.FocusedElement;
            if (focused is not null)
            {
                var text = ExtractFromElementOrAncestors(focused, trace);
                if (!string.IsNullOrWhiteSpace(text)) return text;
            }
        }
        catch
        {
            trace.Add("uia-err");
        }

        // 回退到经典 Win32 Edit / RichEdit 的 EM_GETSEL + WM_GETTEXT
        try
        {
            var text = ReadWin32EditSelection(foregroundHwnd);
            if (!string.IsNullOrWhiteSpace(text))
            {
                trace.Add("win32-edit");
                return text;
            }
        }
        catch
        {
        }

        return null;
    }

    private static string? ExtractFromElementOrAncestors(AutomationElement start, List<string> trace)
    {
        var walker = TreeWalker.ControlViewWalker;
        var current = start;
        for (var depth = 0; depth < 6 && current is not null; depth++)
        {
            if (current.TryGetCurrentPattern(TextPattern.Pattern, out var patObj) && patObj is TextPattern textPattern)
            {
                var ranges = textPattern.GetSelection();
                if (ranges is { Length: > 0 })
                {
                    var parts = new List<string>(ranges.Length);
                    foreach (var range in ranges)
                    {
                        var chunk = range.GetText(-1);
                        if (!string.IsNullOrEmpty(chunk)) parts.Add(chunk);
                    }
                    var joined = string.Join("\n", parts);
                    if (!string.IsNullOrWhiteSpace(joined))
                    {
                        trace.Add(depth == 0 ? "uia-text" : $"uia-parent({depth})");
                        return joined;
                    }
                }
            }

            try
            {
                current = walker.GetParent(current);
            }
            catch
            {
                break;
            }
        }
        return null;
    }

    private static string? ReadWin32EditSelection(IntPtr fgHwnd)
    {
        if (fgHwnd == IntPtr.Zero) return null;
        var fgThread = NativeMethods.GetWindowThreadProcessId(fgHwnd, out _);
        var curThread = NativeMethods.GetCurrentThreadId();
        var attached = false;
        try
        {
            if (fgThread != 0 && fgThread != curThread)
            {
                attached = NativeMethods.AttachThreadInput(curThread, fgThread, true);
            }
            var focusHwnd = NativeMethods.GetFocus();
            if (focusHwnd == IntPtr.Zero) return null;

            NativeMethods.SendMessage(focusHwnd, NativeMethods.EM_GETSEL, out var start, out var end);
            if (end <= start) return null;

            var len = NativeMethods.SendMessage(focusHwnd, NativeMethods.WM_GETTEXTLENGTH, IntPtr.Zero, IntPtr.Zero).ToInt32();
            if (len <= 0 || len > 500_000) return null;

            var sb = new StringBuilder(len + 2);
            NativeMethods.SendMessage(focusHwnd, NativeMethods.WM_GETTEXT, (IntPtr)(len + 1), sb);
            var full = sb.ToString();
            if (start >= 0 && end <= full.Length)
            {
                return full[start..end];
            }
        }
        finally
        {
            if (attached) NativeMethods.AttachThreadInput(curThread, fgThread, false);
        }
        return null;
    }
}
