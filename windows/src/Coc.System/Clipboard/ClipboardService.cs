using System.Collections.Specialized;
using System.IO;
using System.Windows;
using System.Windows.Media.Imaging;

namespace Coc.Platform.Clipboard;

/// <summary>剪贴板操作封装（带短暂占用重试与自写过滤）。</summary>
public static class ClipboardService
{
    public static void Copy(string text)
    {
        RunWithRetry(() =>
        {
            global::System.Windows.Clipboard.SetText(text);
            ClipboardWatcher.Shared.IgnoreOwnWrite();
        });
    }

    public static string? ReadString()
    {
        string? result = null;
        RunWithRetry(() =>
        {
            if (global::System.Windows.Clipboard.ContainsText(TextDataFormat.UnicodeText))
                result = global::System.Windows.Clipboard.GetText(TextDataFormat.UnicodeText);
            else if (global::System.Windows.Clipboard.ContainsText())
                result = global::System.Windows.Clipboard.GetText();
        });
        return result;
    }

    internal static void RunWithRetry(Action action, int attempts = 6, int delayMs = 15)
    {
        for (var i = 0; i < attempts; i++)
        {
            try
            {
                action();
                return;
            }
            catch
            {
                if (i == attempts - 1) return;
                Thread.Sleep(delayMs);
            }
        }
    }
}

/// <summary>
/// 剪贴板快照：模拟 Ctrl+C / Ctrl+V 前保存原内容，操作后立即恢复，避免污染用户剪贴板。
/// </summary>
public sealed class ClipboardSnapshot
{
    private string? _unicodeText;
    private string? _html;
    private string? _rtf;
    private StringCollection? _files;
    private byte[]? _imagePng;
    private bool _hadData;

    public ClipboardSnapshot()
    {
        ClipboardService.RunWithRetry(() =>
        {
            if (global::System.Windows.Clipboard.ContainsText(TextDataFormat.UnicodeText))
            {
                _unicodeText = global::System.Windows.Clipboard.GetText(TextDataFormat.UnicodeText);
                _hadData = true;
            }
            if (global::System.Windows.Clipboard.ContainsText(TextDataFormat.Html))
            {
                _html = global::System.Windows.Clipboard.GetText(TextDataFormat.Html);
                _hadData = true;
            }
            if (global::System.Windows.Clipboard.ContainsText(TextDataFormat.Rtf))
            {
                _rtf = global::System.Windows.Clipboard.GetText(TextDataFormat.Rtf);
                _hadData = true;
            }
            if (global::System.Windows.Clipboard.ContainsFileDropList())
            {
                var list = global::System.Windows.Clipboard.GetFileDropList();
                if (list is { Count: > 0 })
                {
                    var files = new StringCollection();
                    foreach (var f in list)
                    {
                        if (f is not null) files.Add(f);
                    }
                    _files = files;
                    _hadData = true;
                }
            }
            if (!_hadData && global::System.Windows.Clipboard.ContainsImage())
            {
                var img = global::System.Windows.Clipboard.GetImage();
                if (img is not null)
                {
                    var encoder = new PngBitmapEncoder();
                    encoder.Frames.Add(BitmapFrame.Create(img));
                    using var ms = new MemoryStream();
                    encoder.Save(ms);
                    _imagePng = ms.ToArray();
                    _hadData = true;
                }
            }
        });
    }

    public void Restore()
    {
        ClipboardService.RunWithRetry(() =>
        {
            if (!_hadData)
            {
                global::System.Windows.Clipboard.Clear();
                ClipboardWatcher.Shared.IgnoreOwnWrite();
                return;
            }

            var data = new DataObject();
            if (_unicodeText is not null) data.SetText(_unicodeText, TextDataFormat.UnicodeText);
            if (_html is not null) data.SetText(_html, TextDataFormat.Html);
            if (_rtf is not null) data.SetText(_rtf, TextDataFormat.Rtf);
            if (_files is not null) data.SetFileDropList(_files);
            if (_imagePng is not null)
            {
                using var ms = new MemoryStream(_imagePng);
                var bmp = new BitmapImage();
                bmp.BeginInit();
                bmp.CacheOption = BitmapCacheOption.OnLoad;
                bmp.StreamSource = ms;
                bmp.EndInit();
                bmp.Freeze();
                data.SetImage(bmp);
            }

            global::System.Windows.Clipboard.SetDataObject(data, true);
            ClipboardWatcher.Shared.IgnoreOwnWrite();
        });
    }
}
