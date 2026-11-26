using System.IO;
using System.Runtime.CompilerServices;
using System.Windows;
using System.Windows.Input;
using Coc.App.Components;
using Coc.App.Translate;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Services;
using Xunit;

namespace Coc.Tests;

public sealed class UITests
{
    private sealed class StubClient(Func<ServiceConfig, TranslateRequest, IEnumerable<TranslationEvent>> handler) : ITranslationClient
    {
        public async IAsyncEnumerable<TranslationEvent> StreamAsync(
            ServiceConfig config,
            TranslateRequest request,
            [EnumeratorCancellation] CancellationToken ct = default)
        {
            foreach (var ev in handler(config, request))
            {
                await Task.Yield();
                yield return ev;
            }
        }
    }

    [Fact]
    public void PanelGeometryCalculations()
    {
        var insets = StageInsets.Translate;
        var screen = new Rect(0, 0, 1440, 900);

        var centered = PanelGeometry.InitialFrame(
            configuredWidth: 520,
            contentHeight: 300,
            maxWindowHeight: 680,
            position: WindowPosition.Center,
            mouseLocation: new Point(0, 0),
            workArea: screen,
            lastOrigin: null,
            insets: insets);

        Assert.Equal(520 + insets.Horizontal * 2, centered.Width);
        Assert.Equal(520, PanelGeometry.CardWidth(centered.Width, insets));

        var savedOrigin = PanelGeometry.VisibleOrigin(centered, insets);
        var restored = PanelGeometry.InitialFrame(
            configuredWidth: 520,
            contentHeight: 300,
            maxWindowHeight: 680,
            position: WindowPosition.Last,
            mouseLocation: new Point(0, 0),
            workArea: screen,
            lastOrigin: savedOrigin,
            insets: insets);

        Assert.True(Math.Abs(restored.Left - centered.Left) < 0.5);
        Assert.True(Math.Abs(restored.Top - centered.Top) < 0.5);

        // 鼠标靠近右下角时，可见卡片不能超出屏幕右边界和底边界
        var clamped = PanelGeometry.InitialFrame(
            configuredWidth: 520,
            contentHeight: 360,
            maxWindowHeight: 680,
            position: WindowPosition.Mouse,
            mouseLocation: new Point(1400, 860),
            workArea: screen,
            lastOrigin: null,
            insets: insets);

        Assert.True(clamped.Right - insets.Horizontal <= screen.Right);
        Assert.True(clamped.Bottom - insets.Bottom <= screen.Bottom);

        // 内容变高时顶边保持不动
        var resized = PanelGeometry.ResizedFrame(centered, 420, 680, screen, insets);
        Assert.NotNull(resized);
        Assert.True(Math.Abs(resized!.Value.Top - centered.Top) < 0.5);
        Assert.Equal(420, resized.Value.Height);

        // 高度变化小于等于 1px 时不触发调整
        Assert.Null(PanelGeometry.ResizedFrame(resized.Value, 420.4, 680, screen, insets));
    }

    [Fact]
    public void KeyRouterResolution()
    {
        Assert.Equal(TranslatePanelCommand.Escape, TranslateKeyRouter.Resolve(Key.Escape, ModifierKeys.None));
        Assert.Equal(TranslatePanelCommand.SelectAdjacentService(1), TranslateKeyRouter.Resolve(Key.Tab, ModifierKeys.Control));
        Assert.Equal(TranslatePanelCommand.SelectAdjacentService(-1), TranslateKeyRouter.Resolve(Key.Tab, ModifierKeys.Control | ModifierKeys.Shift));
        Assert.Equal(TranslatePanelCommand.CopyActiveResult, TranslateKeyRouter.Resolve(Key.C, ModifierKeys.Control | ModifierKeys.Shift));
        Assert.Equal(TranslatePanelCommand.TogglePin, TranslateKeyRouter.Resolve(Key.P, ModifierKeys.Control));
        Assert.Equal(TranslatePanelCommand.ToggleSplitCompare, TranslateKeyRouter.Resolve(Key.Oem5, ModifierKeys.Control));
        Assert.Equal(TranslatePanelCommand.SelectAdjacentService(-1), TranslateKeyRouter.Resolve(Key.OemOpenBrackets, ModifierKeys.Control));
        Assert.Equal(TranslatePanelCommand.SelectAdjacentService(1), TranslateKeyRouter.Resolve(Key.OemCloseBrackets, ModifierKeys.Control));
        Assert.Equal(TranslatePanelCommand.CopyResult(2), TranslateKeyRouter.Resolve(Key.D3, ModifierKeys.Control));
        Assert.Null(TranslateKeyRouter.Resolve(Key.A, ModifierKeys.None));
    }

    [Fact]
    public async Task TranslationViewModelWorkflow()
    {
        var dir = Path.Combine(Path.GetTempPath(), $"coc-test-vm-{Guid.NewGuid():N}");
        try
        {
            var settings = new AppSettings(Path.Combine(dir, "settings.json"));
            var autoSvc = ServiceConfig.MakeDefault(ServiceType.Google);
            autoSvc.Name = "Google";
            autoSvc.Enabled = true;

            var manualSvc = ServiceConfig.MakeDefault(ServiceType.OpenAI);
            manualSvc.Name = "DeepSeek · 解释";
            manualSvc.Enabled = true;
            manualSvc.ManualTrigger = true;

            settings.Data.Services = [autoSvc, manualSvc];
            settings.Data.AutoCopyFirstResult = true;
            settings.Data.HistoryEnabled = true;

            var history = new HistoryStore(Path.Combine(dir, "history.json"));
            var copiedTexts = new List<string>();
            var toasts = new List<string>();

            var client = new StubClient((cfg, _) =>
            {
                if (cfg.Type == ServiceType.Google)
                    return [TranslationEvent.Full("  你好  ")];
                return
                [
                    TranslationEvent.Reasoning("正在思考词义"),
                    TranslationEvent.Delta("常用问候语")
                ];
            });

            var vm = new TranslationViewModel(
                settingsStore: settings,
                historyStore: history,
                translator: client,
                copyToClipboard: copiedTexts.Add,
                showToast: (msg, _) => toasts.Add(msg),
                dispatchToUi: action => action());

            Assert.Equal(2, vm.Results.Count);
            Assert.Equal(autoSvc.Id, vm.ActiveResult?.Id);

            vm.Load("hello", TranslateMode.Selection, translateNow: true);
            await Task.Delay(80);

            var first = vm.Results[0];
            var second = vm.Results[1];
            Assert.True(first.Started);
            Assert.False(first.Loading);
            Assert.Equal("你好", first.Text);
            Assert.False(second.Started);
            Assert.Equal(["你好"], copiedTexts);
            Assert.Single(history.Items);

            // 切换到按需服务时自动触发请求
            vm.SelectService(second);
            await Task.Delay(80);
            Assert.True(second.Started);
            Assert.Equal("正在思考词义", second.Reasoning);
            Assert.Equal("常用问候语", second.Text);
            Assert.Equal(2, history.Items[0].Results.Count);

            // 收藏与清空输入
            vm.ToggleFavorite();
            Assert.True(vm.Favorite);
            Assert.True(history.Items[0].Favorite);
            Assert.Equal("已收藏", toasts.Last());

            vm.ClearInput();
            Assert.Equal("", vm.Input);
            Assert.Null(vm.LastRequest);
            Assert.Equal("", first.Text);
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
        }
    }

    [Fact]
    public void RichTextMarkdownPreprocessing()
    {
        var preprocessed = MarkdownRenderer.Preprocess("## 标题\n- 第一项\n* 第二项");
        Assert.Contains("**标题**", preprocessed);
        Assert.Contains("• 第一项", preprocessed);
        Assert.Contains("• 第二项", preprocessed);
    }
}
