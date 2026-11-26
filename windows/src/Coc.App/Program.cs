using System.Windows;
using Coc.App.AppShell;
using Coc.App.Tray;
using Coc.Core.Storage;
using Coc.Platform.Clipboard;
using Coc.Platform.Hotkey;

namespace Coc.App;

public sealed class CocApplication : Application
{
    private const string SingleInstanceMutexName = "Local\\CocTranslatorSingleInstanceMutex";
    private const string SingleInstanceEventName = "Local\\CocTranslatorActivateEvent";

    private readonly string[] _args;
    private EventWaitHandle? _activateEvent;
    private WindowManager? _windows;
    private ActionCoordinator? _actions;
    private TrayIconController? _tray;

    public CocApplication(string[] args)
    {
        _args = args;
        ShutdownMode = ShutdownMode.OnExplicitShutdown;
    }

    [STAThread]
    public static int Main(string[] args)
    {
        if (args.Contains("--selftest", StringComparer.OrdinalIgnoreCase))
        {
            return SelfTest.RunAsync().GetAwaiter().GetResult();
        }

        using var mutex = new Mutex(true, SingleInstanceMutexName, out var createdNew);
        if (!createdNew)
        {
            try
            {
                using var evt = EventWaitHandle.OpenExisting(SingleInstanceEventName);
                evt.Set();
            }
            catch
            {
            }
            return 0;
        }

        var app = new CocApplication(args);
        return app.Run();
    }

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _windows = new WindowManager();
        _actions = new ActionCoordinator(_windows);
        _tray = new TrayIconController(_windows, _actions, Shutdown);
        _tray.Setup();

        HotkeyManager.Shared.Triggered += action => Dispatcher.BeginInvoke(() => _actions.Perform(action));
        HotkeyManager.Shared.Reload(AppSettings.Shared.HotkeyBindings);
        ClipboardWatcher.Shared.Start();

        AppSettings.Shared.HotkeysChanged += () =>
            Dispatcher.BeginInvoke(() => HotkeyManager.Shared.Reload(AppSettings.Shared.HotkeyBindings));

        StartSecondInstanceListener();
        HandleLaunchArguments(_args);
    }

    protected override void OnExit(ExitEventArgs e)
    {
        AppSettings.Shared.SaveNow();
        HistoryStore.Shared.SaveNow();
        _tray?.Dispose();
        HotkeyManager.Shared.Dispose();
        ClipboardWatcher.Shared.Dispose();
        _activateEvent?.Dispose();
        base.OnExit(e);
    }

    private void StartSecondInstanceListener()
    {
        _activateEvent = new EventWaitHandle(false, EventResetMode.AutoReset, SingleInstanceEventName);
        var thread = new Thread(() =>
        {
            while (_activateEvent is not null)
            {
                try
                {
                    if (_activateEvent.WaitOne())
                    {
                        Dispatcher.BeginInvoke(() => _windows?.ShowInput());
                    }
                }
                catch
                {
                    break;
                }
            }
        })
        { IsBackground = true };
        thread.Start();
    }

    private void HandleLaunchArguments(string[] args)
    {
        var dumpIdx = Array.IndexOf(args, "--dump-ui");
        if (dumpIdx >= 0 && dumpIdx + 1 < args.Length)
        {
            _ = UiSnapshotExporter.RunAsync(args[dumpIdx + 1], Shutdown);
            return;
        }

        var showIdx = Array.IndexOf(args, "--show");
        if (showIdx >= 0 && showIdx + 1 < args.Length)
        {
            _windows?.TranslateWindow.ShowTranslate(args[showIdx + 1], Core.Models.TranslateMode.Selection);
            return;
        }

        if (args.Contains("--history", StringComparer.OrdinalIgnoreCase))
        {
            _windows?.OpenHistory();
            return;
        }

        var settingsIdx = Array.IndexOf(args, "--settings");
        if (settingsIdx >= 0)
        {
            SettingsTab? tab = null;
            if (settingsIdx + 1 < args.Length && Enum.TryParse<SettingsTab>(args[settingsIdx + 1], true, out var parsed))
                tab = parsed;
            _windows?.OpenSettings(tab);
            return;
        }

        if (args.Contains("--silent", StringComparer.OrdinalIgnoreCase))
        {
            return;
        }

        if (args.Contains("--welcome", StringComparer.OrdinalIgnoreCase) || !AppSettings.Shared.Data.Onboarded)
        {
            _windows?.OpenWelcome();
        }
    }
}
