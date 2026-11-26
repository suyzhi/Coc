using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Coc.App.History;
using Coc.App.Settings;
using Coc.App.Theme;
using Coc.App.Translate;
using Coc.App.Welcome;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;

namespace Coc.App.AppShell;

/// <summary>
/// `Coc.exe --dump-ui <dir>`：依次打开并渲染应用全部原生 WPF 界面为高分辨率 PNG，便于可视化验收。
/// </summary>
public static class UiSnapshotExporter
{
    public static async Task RunAsync(string outputDir, Action onFinished)
    {
        Directory.CreateDirectory(outputDir);

        var tempDir = Path.Combine(Path.GetTempPath(), $"coc-snapshot-{Guid.NewGuid():N}");
        Directory.CreateDirectory(tempDir);

        var prevSplit = AppSettings.Shared.Data.SplitCompareMode;
        var prevClose = AppSettings.Shared.Data.CloseOnDeactivate;

        try
        {
            AppSettings.Shared.Data.CloseOnDeactivate = false;

            // 1. 欢迎引导页
            var welcome = new WelcomeWindow(() => { });
            await RenderWindowAsync(welcome, Path.Combine(outputDir, "01_welcome.png"), 470, 620, transparentBackdrop: false);
            welcome.Close();

            // 2. 翻译主浮窗（单栏聚焦，使用真实 Bing 翻译 + 演示用流式结果）
            var sampleSettings = new AppSettings(Path.Combine(tempDir, "settings.json"));
            var bingCfg = ServiceConfig.MakeDefault(ServiceType.Bing);
            var dsCfg = ServiceConfig.MakeDefault(ServiceType.OpenAI);
            dsCfg.Name = "DeepSeek";
            dsCfg.Enabled = true;
            var explainCfg = ServiceConfig.MakeDefault(ServiceType.OpenAI);
            explainCfg.Name = "DeepSeek · 解释";
            explainCfg.Enabled = true;
            explainCfg.ManualTrigger = true;
            sampleSettings.Data.Services = [bingCfg, dsCfg, explainCfg];
            sampleSettings.Data.SplitCompareMode = false;

            var sampleHistory = new HistoryStore(Path.Combine(tempDir, "history.json"));
            var vm = new TranslationViewModel(
                settingsStore: sampleSettings,
                historyStore: sampleHistory,
                translator: new SnapshotDemoClient(),
                copyToClipboard: _ => { },
                showToast: (_, _) => { },
                dispatchToUi: action => Application.Current.Dispatcher.BeginInvoke(action));

            AppSettings.Shared.Data.SplitCompareMode = false;
            var tw = new TranslateWindow(vm);
            tw.ShowTranslate("The quick brown fox jumps over the lazy dog.", TranslateMode.Selection, translate: true);
            await WaitFramesAsync(380);
            await RenderWindowAsync(tw, Path.Combine(outputDir, "02_translate_focused.png"), tw.Width, tw.Height, transparentBackdrop: true);

            // 3. 翻译主浮窗（双栏分栏对比模式）
            AppSettings.Shared.Data.SplitCompareMode = true;
            AppSettings.Shared.NotifyChanged();
            await WaitFramesAsync(320);
            await RenderWindowAsync(tw, Path.Combine(outputDir, "03_translate_split.png"), tw.Width, tw.Height, transparentBackdrop: true);
            tw.Hide();
            AppSettings.Shared.Data.SplitCompareMode = false;

            // 4. 历史记录与收藏（写入示例历史供预览后还原）
            var histBackup = HistoryStore.Shared.Items.ToList();
            var demoId1 = Guid.NewGuid();
            var demoId2 = Guid.NewGuid();
            HistoryStore.Shared.Upsert(new HistoryItem
            {
                Id = demoId1,
                Date = DateTimeOffset.Now.AddMinutes(-12),
                Source = "serendipity",
                From = Language.En,
                To = Language.ZhHans,
                Favorite = true,
                Results =
                [
                    new("Bing 翻译", "意外发现珍奇事物的运气；机缘巧合"),
                    new("DeepSeek", "**音标**：/ˌser.ənˈdɪp.ə.ti/\n- **n.** 意外发现珍宝的运气；不期而遇的美好\n- 例句：Finding this café was pure serendipity.（发现这家咖啡馆纯属意外之喜。）")
                ]
            }, enabled: true, limit: 1000);
            HistoryStore.Shared.Upsert(new HistoryItem
            {
                Id = demoId2,
                Date = DateTimeOffset.Now.AddMinutes(-2),
                Source = "The quick brown fox jumps over the lazy dog.",
                From = Language.En,
                To = Language.ZhHans,
                Favorite = false,
                Results =
                [
                    new("Bing 翻译", "那只敏捷的棕色狐狸跳过了那只懒狗。"),
                    new("DeepSeek", "敏捷的棕色狐狸跃过了那只懒狗。")
                ]
            }, enabled: true, limit: 1000);

            var historyWin = new HistoryWindow(_ => { });
            await RenderWindowAsync(historyWin, Path.Combine(outputDir, "04_history.png"), 860, 560, transparentBackdrop: false);
            historyWin.Close();

            HistoryStore.Shared.Delete([demoId1, demoId2]);
            if (histBackup.Count == 0) HistoryStore.Shared.SaveNow();

            // 5-8. 偏好设置 4 个标签页
            var settingsWin = new SettingsWindow(() => { }, () => { });
            settingsWin.Show();
            await WaitFramesAsync(250);

            var tabShots = new (SettingsTab Tab, string File)[]
            {
                (SettingsTab.General, "05_settings_general.png"),
                (SettingsTab.Services, "06_settings_services.png"),
                (SettingsTab.Shortcuts, "07_settings_shortcuts.png"),
                (SettingsTab.Advanced, "08_settings_advanced.png")
            };
            foreach (var (tab, file) in tabShots)
            {
                settingsWin.SelectTab(tab);
                await WaitFramesAsync(260);
                await RenderVisualToPngAsync(settingsWin, Path.Combine(outputDir, file), 880, 640, transparentBackdrop: false);
                if (tab == SettingsTab.Services)
                {
                    settingsWin.SelectServiceByIndex(2); // DeepSeek AI 编辑器
                    await WaitFramesAsync(260);
                    await RenderVisualToPngAsync(settingsWin, Path.Combine(outputDir, "06b_settings_services_ai.png"), 880, 640, transparentBackdrop: false);
                }
            }
            settingsWin.Close();
        }
        finally
        {
            AppSettings.Shared.Data.SplitCompareMode = prevSplit;
            AppSettings.Shared.Data.CloseOnDeactivate = prevClose;
            try { Directory.Delete(tempDir, recursive: true); } catch { }
            onFinished();
        }
    }

    private static async Task RenderWindowAsync(Window window, string filePath, double width, double height, bool transparentBackdrop)
    {
        if (!window.IsVisible) window.Show();
        window.UpdateLayout();
        await WaitFramesAsync(260);
        await RenderVisualToPngAsync(window, filePath, Math.Max(width, window.ActualWidth), Math.Max(height, window.ActualHeight), transparentBackdrop);
    }

    private static Task RenderVisualToPngAsync(Window window, string filePath, double width, double height, bool transparentBackdrop)
    {
        const double scale = 1.5;
        var visual = window.Content as FrameworkElement ?? window;
        visual.UpdateLayout();

        var w = Math.Max(100, visual.ActualWidth > 10 ? visual.ActualWidth : width);
        var h = Math.Max(80, visual.ActualHeight > 10 ? visual.ActualHeight : height);
        var pad = transparentBackdrop ? 26.0 : 0.0;
        var outW = w + pad * 2;
        var outH = h + pad * 2;
        var pxW = (int)Math.Ceiling(outW * scale);
        var pxH = (int)Math.Ceiling(outH * scale);

        var rtb = new RenderTargetBitmap(pxW, pxH, 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        var dv = new DrawingVisual();
        using (var dc = dv.RenderOpen())
        {
            if (transparentBackdrop)
            {
                var bg = ThemePalette.IsDark
                    ? new LinearGradientBrush(Color.FromRgb(0x1E, 0x22, 0x35), Color.FromRgb(0x14, 0x16, 0x22), 45)
                    : new LinearGradientBrush(Color.FromRgb(0xE2, 0xE9, 0xF7), Color.FromRgb(0xEF, 0xE5, 0xF8), 45);
                dc.DrawRectangle(bg, null, new Rect(0, 0, outW, outH));
            }
            else
            {
                dc.DrawRectangle(ThemePalette.WindowBackground, null, new Rect(0, 0, outW, outH));
            }
            dc.DrawRectangle(new VisualBrush(visual) { Stretch = Stretch.None }, null, new Rect(pad, pad, w, h));
        }
        rtb.Render(dv);

        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(rtb));
        using var fs = File.Create(filePath);
        encoder.Save(fs);
        return Task.CompletedTask;
    }

    private static async Task WaitFramesAsync(int ms)
    {
        await Task.Delay(ms);
        await Application.Current.Dispatcher.InvokeAsync(() => { }, DispatcherPriority.Render);
    }

    private sealed class SnapshotDemoClient : Services.ITranslationClient
    {
        public async IAsyncEnumerable<Services.TranslationEvent> StreamAsync(
            ServiceConfig config,
            Services.TranslateRequest request,
            [global::System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct = default)
        {
            await Task.Delay(40, ct);
            if (config.Type == ServiceType.Bing)
            {
                yield return Services.TranslationEvent.Full("那只敏捷的棕色狐狸跳过了那只懒狗。");
            }
            else
            {
                yield return Services.TranslationEvent.Reasoning("原文是经典的英文全字母句（pangram），直译应保留轻快节奏与完整意象。");
                yield return Services.TranslationEvent.Delta("敏捷的棕色狐狸跃过了那只懒狗。");
            }
        }
    }
}
