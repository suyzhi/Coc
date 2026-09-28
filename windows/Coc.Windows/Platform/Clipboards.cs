using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using Coc.Core;

namespace Coc.Platform;

/// <summary>剪贴板快照：模拟 Ctrl+C 前保存，读取完毕后恢复，不污染用户剪贴板。</summary>
public sealed class ClipboardSnapshot
{
    private readonly DataObject? _backup;
    private readonly bool _hadData;

    public ClipboardSnapshot()
    {
        try
        {
            var src = System.Windows.Clipboard.GetDataObject();
            _hadData = src is not null && src.GetFormats().Length > 0;
            if (!_hadData || src is null) return;

            var backup = new DataObject();
            foreach (var format in src.GetFormats())
            {
                try
                {
                    var value = src.GetData(format, true);
                    switch (value)
                    {
                        case null:
                            break;
                        case MemoryStream ms:
                            var copy = new MemoryStream(ms.Length > 0 && ms.CanSeek ? (int)ms.Length : 0);
                            if (ms.CanSeek) ms.Position = 0;
                            ms.CopyTo(copy);
                            copy.Position = 0;
                            backup.SetData(format, copy);
                            break;
                        case byte[] bytes:
                            backup.SetData(format, bytes.ToArray());
                            break;
                        case string s:
                            backup.SetData(format, s);
                            break;
                        default:
                            backup.SetData(format, value);
                            break;
                    }
                }
                catch { /* 个别格式取不到就跳过，不影响其它格式 */ }
            }
            _backup = backup;
        }
        catch (Exception ex)
        {
            Log.Warn("剪贴板快照失败：" + ex.Message);
        }
    }

    public void Restore()
    {
        if (!_hadData || _backup is null) return;
        try
        {
            for (var i = 0; i < 3; i++)
            {
                try
                {
                    System.Windows.Clipboard.SetDataObject(_backup, true);
                    return;
                }
                catch (COMException) { Thread.Sleep(40); }
            }
        }
        catch (Exception ex) { Log.Warn("恢复剪贴板失败：" + ex.Message); }
    }
}

public static class Clipboards
{
    public static void SetText(string text)
    {
        for (var i = 0; i < 3; i++)
        {
            try
            {
                System.Windows.Clipboard.SetDataObject(text, true);
                return;
            }
            catch (COMException) { Thread.Sleep(40); }
        }
    }

    public static string? GetText()
    {
        try { return System.Windows.Clipboard.ContainsText() ? System.Windows.Clipboard.GetText() : null; }
        catch { return null; }
    }

    /// <summary>剪贴板变化序号，用来判断目标应用是否已经写入剪贴板。</summary>
    [DllImport("user32.dll")]
    private static extern uint GetClipboardSequenceNumber();

    public static uint Sequence => GetClipboardSequenceNumber();
}
