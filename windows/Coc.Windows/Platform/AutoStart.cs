using System.Diagnostics;
using Microsoft.Win32;

namespace Coc.Platform;

/// <summary>开机自启（对应 macOS 的 SMAppService）。</summary>
public static class AutoStart
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string ValueName = "Coc";

    private static string? ExePath
    {
        get
        {
            var path = Environment.ProcessPath;
            if (string.IsNullOrEmpty(path)) return null;
            return path.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? path : null;
        }
    }

    public static bool IsEnabled
    {
        get
        {
            try
            {
                using var key = Registry.CurrentUser.OpenSubKey(RunKey, false);
                return key?.GetValue(ValueName) is string s && s.Length > 0;
            }
            catch { return false; }
        }
    }

    public static bool Enable(out string? error)
    {
        error = null;
        try
        {
            var exe = ExePath;
            if (exe is null) { error = "当前不是以可执行文件方式运行，无法设置开机自启"; return false; }
            using var key = Registry.CurrentUser.CreateSubKey(RunKey, true);
            if (key is null) { error = "无法写入注册表"; return false; }
            key.SetValue(ValueName, $"\"{exe}\" --tray", RegistryValueKind.String);
            return true;
        }
        catch (Exception ex) { error = ex.Message; return false; }
    }

    public static bool Disable(out string? error)
    {
        error = null;
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey, true);
            key?.DeleteValue(ValueName, false);
            return true;
        }
        catch (Exception ex) { error = ex.Message; return false; }
    }
}
