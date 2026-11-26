using System.IO;
using Coc.Core.Storage;

namespace Coc.Platform.Selection;

/// <summary>划词诊断日志（仅记录应用名、取词方式与字数，绝不记录选中文本内容）。</summary>
public static class SelectionLog
{
    private const long MaxBytes = 512 * 1024;
    private static readonly object Gate = new();

    public static void Write(string entry)
    {
        try
        {
            var path = AppPaths.SelectionLogPath;
            lock (Gate)
            {
                if (File.Exists(path) && new FileInfo(path).Length > MaxBytes)
                {
                    var backup = path + ".old";
                    File.Move(path, backup, overwrite: true);
                }
                File.AppendAllText(path, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff}] {entry}{Environment.NewLine}");
            }
        }
        catch
        {
        }
    }
}
