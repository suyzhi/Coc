using System.Diagnostics;
using System.IO;

namespace Coc.Platform.Selection;

public enum AppEngine
{
    Electron,
    Chromium,
    Native
}

public static class AppInspector
{
    private static readonly HashSet<string> TerminalProcessNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "windowsterminal", "wt", "conhost", "cmd", "powershell", "pwsh",
        "wezterm-gui", "wezterm", "alacritty", "mintty", "kitty", "hyper",
        "tabby", "warp", "putty", "mobaxterm", "fluentterminal", "cmder",
        "conemu", "conemu64", "termius", "rio", "ghostty"
    };

    private static readonly HashSet<string> ChromiumProcessNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "chrome", "msedge", "brave", "vivaldi", "opera", "arc", "chromium", "thorium", "yandex"
    };

    private static readonly HashSet<string> ElectronProcessNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "code", "code - insiders", "cursor", "windsurf", "antigravity",
        "electron", "obsidian", "notion", "slack", "discord", "feishu", "lark", "postman"
    };

    public static bool IsTerminalProcessName(string? processName)
    {
        if (string.IsNullOrWhiteSpace(processName)) return false;
        var clean = Path.GetFileNameWithoutExtension(processName.Trim());
        return TerminalProcessNames.Contains(clean) ||
               clean.Contains("term", StringComparison.OrdinalIgnoreCase);
    }

    public static AppEngine DetectEngine(string? processName)
    {
        if (string.IsNullOrWhiteSpace(processName)) return AppEngine.Native;
        var clean = Path.GetFileNameWithoutExtension(processName.Trim());
        if (ElectronProcessNames.Contains(clean)) return AppEngine.Electron;
        if (ChromiumProcessNames.Contains(clean)) return AppEngine.Chromium;
        return AppEngine.Native;
    }

    public static string? GetProcessName(int pid)
    {
        try
        {
            using var proc = Process.GetProcessById(pid);
            return proc.ProcessName;
        }
        catch
        {
            return null;
        }
    }
}
