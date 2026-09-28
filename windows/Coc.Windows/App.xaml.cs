using System.Drawing;
using System.IO;
using System.Windows;
using Coc.Core;
using Coc.Platform;
using Coc.Services;
using Coc.UI;
using WinForms = System.Windows.Forms;

namespace Coc;

public partial class App : Application
{
    private WinForms.NotifyIcon? _tray;
    private Mutex? _mutex;
    private EventWaitHandle? _showSignal;
    private bool _shuttingDown;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        var args = e.Args;

        if (args.Contains("--selftest"))
        {
            Environment.ExitCode = RunSelfTest();
            Shutdown(Environment.ExitCode);
            return;
        }

        // 单实例
        _mutex = new Mutex(true, @"Local\CocTranslatorSingleInstance", out var isNew);
        if (!isNew)
        {
            try
            {
                if (EventWaitHandle.TryOpenExisting(@"Local\CocTranslatorShow", out var handle))
                {
                    handle.Set();
                    handle.Dispose();
                }
            }
            catch { }
            Shutdown(0);
            return;
        }

        AppSettings.Shared.Load();
        HistoryStore.Shared.Load();

        BuildTray();

        HotkeyManager.Shared.Init();
        HotkeyManager.Shared.Triggered += action => Dispatcher.BeginInvoke(new Action(() => Perform(action)));
        HotkeyManager.Shared.Reload();

        var lastHotkeys = AppSettings.Shared.Data.Hotkeys;
        AppSettings.Shared.Changed += () =>
        {
            var current = AppSettings.Shared.Data.Hotkeys;
            if (!SameHotkeys(lastHotkeys, current))
            {
                lastHotkeys = current;
                Dispatcher.BeginInvoke(new Action(() =>
                {
                    HotkeyManager.Shared.Reload();
                    RefreshTrayMenu();
                }));
            }
            Dispatcher.BeginInvoke(new Action(() => TranslateWindow.Shared.ApplySettings()));
        };

        StartShowListener();

        // 命令行
        var showIndex = Array.IndexOf(args, "--show");
        if (showIndex >= 0 && showIndex + 1 < args.Length)
        {
            try { TranslateWindow.Shared.ShowPanel(args[showIndex + 1], TranslateMode.Selection); }
            catch (Exception ex) { Log.Warn("--show 失败：" + ex); }
        }
        else if (args.Contains("--settings"))
        {
            var tabIndex = Array.IndexOf(args, "--settings");
            var tab = tabIndex + 1 < args.Length ? args[tabIndex + 1] : null;
            try { SettingsWindow.Shared.ShowAndActivate(tab); }
            catch (Exception ex) { Log.Warn("--settings 失败：" + ex); }
        }
        else if (args.Contains("--history"))
        {
            HistoryWindow.Shared.ShowAndActivate();
        }
        else if (args.Contains("--welcome") || !AppSettings.Shared.Data.Onboarded)
        {
            WelcomeWindow.Shared.ShowAndActivate();
        }
    }

    private static bool SameHotkeys(Dictionary<string, KeyCombo> a, Dictionary<string, KeyCombo> b)
    {
        if (a.Count != b.Count) return false;
        foreach (var (k, v) in a)
        {
            if (!b.TryGetValue(k, out var other) || other is null || !other.Equals(v)) return false;
        }
        return true;
    }

    private int RunSelfTest()
    {
        ConsoleHelper.Ensure();
        var exit = 0;
        var thread = new Thread(() =>
        {
            try { exit = SelfTest.Run().GetAwaiter().GetResult(); }
            catch (Exception ex)
            {
                Console.WriteLine("自检异常：" + ex);
                Log.Warn("自检异常：" + ex);
                exit = 1;
            }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        thread.Join();
        return exit;
    }

    private void StartShowListener()
    {
        _showSignal = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\CocTranslatorShow");
        var thread = new Thread(() =>
        {
            while (true)
            {
                try
                {
                    if (!_showSignal.WaitOne()) continue;
                    if (_shuttingDown) return;
                    Dispatcher.BeginInvoke(new Action(() => TranslateWindow.Shared.ToggleInput()));
                }
                catch { return; }
            }
        }) { IsBackground = true };
        thread.Start();
    }

    // ---------- 托盘 ----------

    private void BuildTray()
    {
        try
        {
            _tray = new WinForms.NotifyIcon
            {
                Icon = LoadAppIcon(),
                Text = "Coc 翻译：划词 / 截图 / 输入翻译",
            };
            _tray.MouseUp += (_, e) =>
            {
                if (e.Button != WinForms.MouseButtons.Left) return;
                if (AppSettings.Shared.Data.StatusClickOpensInput) TranslateWindow.Shared.ToggleInput();
                else ShowTrayMenu();
            };
            _tray.DoubleClick += (_, _) => TranslateWindow.Shared.ToggleInput();
            RefreshTrayMenu();
            _tray.Visible = true;
        }
        catch (Exception ex)
        {
            // 没有资源管理器外壳（例如运行在独立桌面上）时托盘不可用，其余功能照常
            Log.Warn("托盘图标创建失败：" + ex.Message);
            _tray = null;
        }
    }

    private static Icon LoadAppIcon()
    {
        try
        {
            var stream = GetResourceStream(new Uri("pack://application:,,,/Resources/Coc.ico"))?.Stream;
            if (stream is not null) return new Icon(stream, new System.Drawing.Size(32, 32));
        }
        catch (Exception ex) { Log.Warn("加载托盘图标失败：" + ex.Message); }
        return SystemIcons.Application;
    }

    private void ShowTrayMenu()
    {
        if (_tray?.ContextMenuStrip is { } menu)
        {
            typeof(WinForms.NotifyIcon)
                .GetMethod("ShowContextMenu", System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance)
                ?.Invoke(_tray, null);
        }
    }

    private void RefreshTrayMenu()
    {
        if (_tray is null) return;
        var menu = new WinForms.ContextMenuStrip { ShowImageMargin = false, Font = new Font("Microsoft YaHei UI", 9f) };

        foreach (var action in HotkeyActionInfo.All)
        {
            var combo = AppSettings.Shared.Combo(action);
            var text = combo is null ? action.Title() : $"{action.Title()}\t{combo.Display}";
            var item = new WinForms.ToolStripMenuItem(text) { ShowShortcutKeys = false };
            var captured = action;
            item.Click += (_, _) => Perform(captured);
            menu.Items.Add(item);
        }
        menu.Items.Add(new WinForms.ToolStripSeparator());
        menu.Items.Add(MakeItem("历史记录与收藏…", () => HistoryWindow.Shared.ShowAndActivate()));
        menu.Items.Add(MakeItem("偏好设置…", () => SettingsWindow.Shared.ShowAndActivate()));
        menu.Items.Add(MakeItem("打开数据目录", OpenDataFolder));
        menu.Items.Add(new WinForms.ToolStripSeparator());
        menu.Items.Add(MakeItem("退出 Coc", Quit));
        _tray.ContextMenuStrip = menu;
    }

    private static WinForms.ToolStripMenuItem MakeItem(string text, Action action)
    {
        var item = new WinForms.ToolStripMenuItem(text);
        item.Click += (_, _) => action();
        return item;
    }

    private static void OpenDataFolder()
    {
        try
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(AppPaths.SupportDir) { UseShellExecute = true });
        }
        catch (Exception ex) { Log.Warn("打开数据目录失败：" + ex.Message); }
    }

    public void Quit()
    {
        _shuttingDown = true;
        AppSettings.Shared.SaveNow();
        HistoryStore.Shared.SaveNow();
        HotkeyManager.Shared.Dispose();
        if (_tray is not null) { _tray.Visible = false; _tray.Dispose(); _tray = null; }
        TranslateWindow.Shared.CloseForReal();
        Shutdown(0);
    }

    // ---------- 动作 ----------

    public void Perform(HotkeyAction action)
    {
        switch (action)
        {
            case HotkeyAction.Selection: _ = TranslateSelectionAsync(); break;
            case HotkeyAction.Input: TranslateWindow.Shared.ShowInput(); break;
            case HotkeyAction.Screenshot: _ = ScreenshotTranslateAsync(); break;
            case HotkeyAction.Clipboard: ClipboardTranslate(); break;
            case HotkeyAction.Ocr: _ = SilentOcrAsync(); break;
            case HotkeyAction.Replace: _ = ReplaceSelectionAsync(); break;
        }
    }

    private async Task TranslateSelectionAsync()
    {
        var settings = AppSettings.Shared.Data;
        var raw = await SelectionReader.ReadSelectedTextAsync(settings.UseCopyFallback);
        if (!string.IsNullOrWhiteSpace(raw))
        {
            TranslateWindow.Shared.ShowPanel(TextProcessor.Prepare(raw), TranslateMode.Selection);
        }
        else
        {
            TranslateWindow.Shared.ShowPanel("", TranslateMode.Input, translate: false, hint: "未获取到选中的文本，可直接输入");
        }
    }

    private void ClipboardTranslate()
    {
        var text = Clipboards.GetText() ?? "";
        if (string.IsNullOrWhiteSpace(text))
            TranslateWindow.Shared.ShowPanel("", TranslateMode.Clipboard, translate: false, hint: "剪贴板中没有文本");
        else
            TranslateWindow.Shared.ShowPanel(TextProcessor.Prepare(text), TranslateMode.Clipboard);
    }

    private async Task<string?> CaptureAndRecognizeAsync()
    {
        if (TranslateWindow.Shared.IsVisible && !TranslateWindow.Shared.Vm.Pinned)
        {
            TranslateWindow.Shared.HidePanel();
            await Task.Delay(160);
        }
        var bmp = await ScreenCapture.CaptureRegionAsync();
        if (bmp is null) return null;
        try
        {
            var s = AppSettings.Shared.Data;
            return await OcrService.RecognizeAsync(bmp, s.OcrLanguages, s.OcrMergeParagraphs);
        }
        catch (Exception ex)
        {
            Toast.Show("文字识别失败：" + ex.Message, "close");
            Log.Warn("OCR 失败：" + ex);
            return null;
        }
        finally { bmp.Dispose(); }
    }

    private async Task ScreenshotTranslateAsync()
    {
        var text = await CaptureAndRecognizeAsync();
        if (text is null) return;
        if (string.IsNullOrWhiteSpace(text))
            TranslateWindow.Shared.ShowPanel("", TranslateMode.Screenshot, translate: false, hint: "没有识别到文字");
        else
            TranslateWindow.Shared.ShowPanel(TextProcessor.Prepare(text), TranslateMode.Screenshot);
    }

    private async Task SilentOcrAsync()
    {
        var text = await CaptureAndRecognizeAsync();
        if (text is null) return;
        var trimmed = text.Trim();
        if (trimmed.Length == 0)
        {
            Toast.Show("没有识别到文字", "search");
            return;
        }
        Clipboards.SetText(trimmed);
        if (AppSettings.Shared.Data.OcrShowHud)
            Toast.Show($"已复制识别文字（{trimmed.Length} 字）", "check");
    }

    private async Task ReplaceSelectionAsync()
    {
        var raw = await SelectionReader.ReadSelectedTextAsync(allowCopyFallback: true);
        if (string.IsNullOrWhiteSpace(raw))
        {
            Toast.Show("没有选中文本", "cursor");
            return;
        }
        var services = AppSettings.Shared.EnabledServices;
        var service = services.FirstOrDefault(s => !s.ManualTrigger) ?? services.FirstOrDefault();
        if (service is null)
        {
            Toast.Show("没有可用的翻译服务", "close");
            return;
        }

        var text = raw.Trim();
        var det = LanguageDetector.Detect(text);
        var s = AppSettings.Shared.Data;
        var to = TranslateViewModel.SameFamily(det, s.PrimaryLanguage) ? s.SecondaryLanguage : s.PrimaryLanguage;
        var req = new TranslateRequest { Text = text, From = Language.Auto, Detected = det, To = to, IsWord = false };

        Toast.Show($"正在用 {service.Name} 翻译…", "refresh");
        try
        {
            var result = await TranslatorHub.TranslateAsync(service, req);
            if (result.Length == 0) throw new TranslateException("结果为空");
            await SelectionReader.ReplaceSelectionAsync(result);
            Toast.Show("已替换为" + to.DisplayName(), "check");
        }
        catch (Exception ex)
        {
            Toast.Show("翻译失败：" + ex.Message, "close");
        }
    }
}

/// <summary>WinExe 没有控制台，自检时需要自己接上父进程的控制台。</summary>
public static class ConsoleHelper
{
    private const uint GENERIC_WRITE = 0x40000000;
    private const uint GENERIC_READ = 0x80000000;
    private const uint FILE_SHARE_READ = 1;
    private const uint FILE_SHARE_WRITE = 2;
    private const uint OPEN_EXISTING = 3;
    private const uint ATTACH_PARENT_PROCESS = 0xFFFFFFFF;

    [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool AttachConsole(uint dwProcessId);

    [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateFileW(string lpFileName, uint dwDesiredAccess, uint dwShareMode,
        IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);

    public static void Ensure()
    {
        try
        {
            AttachConsole(ATTACH_PARENT_PROCESS);
            var handle = CreateFileW("CONOUT$", GENERIC_WRITE | GENERIC_READ, FILE_SHARE_WRITE | FILE_SHARE_READ,
                IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero);
            if (handle == IntPtr.Zero || handle == new IntPtr(-1)) return;
            var stream = new FileStream(new Microsoft.Win32.SafeHandles.SafeFileHandle(handle, true), FileAccess.Write);
            var writer = new StreamWriter(stream) { AutoFlush = true };
            Console.SetOut(writer);
        }
        catch { /* 接不上控制台就只写日志文件 */ }
    }
}
