namespace Coc.Core.Storage;

public static class AppPaths
{
    public const string AppId = "local.sdf2014.coc";

    public static string SupportDir
    {
        get
        {
            var baseDir = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
            var dir = Path.Combine(baseDir, "Coc");
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string LogsDir
    {
        get
        {
            var baseDir = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var dir = Path.Combine(baseDir, "Coc", "Logs");
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string SettingsPath => Path.Combine(SupportDir, "settings.json");
    public static string HistoryPath => Path.Combine(SupportDir, "history.json");
    public static string SelectionLogPath => Path.Combine(LogsDir, "selection.log");
}
