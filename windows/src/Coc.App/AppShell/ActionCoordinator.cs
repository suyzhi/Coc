using Coc.App.Components;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Core.Text;
using Coc.Services;
using Coc.Platform.Capture;
using Coc.Platform.Clipboard;
using Coc.Platform.Selection;

namespace Coc.App.AppShell;

/// <summary>协调所有翻译与 OCR 业务流程（划词、输入、截图、剪贴板、静默 OCR、划词替换）。</summary>
public sealed class ActionCoordinator
{
    private readonly WindowManager _windows;
    private readonly ITranslationClient _translator;

    public ActionCoordinator(WindowManager windows, ITranslationClient? translator = null)
    {
        _windows = windows;
        _translator = translator ?? DefaultTranslationClient.Shared;
    }

    public void Perform(HotkeyAction action)
    {
        switch (action)
        {
            case HotkeyAction.Selection:
                _ = TranslateSelectionAsync();
                break;
            case HotkeyAction.Input:
                _windows.ShowInput();
                break;
            case HotkeyAction.Screenshot:
                _ = ScreenshotTranslateAsync();
                break;
            case HotkeyAction.Clipboard:
                ClipboardTranslate();
                break;
            case HotkeyAction.Ocr:
                _ = SilentOcrAsync();
                break;
            case HotkeyAction.Replace:
                _ = ReplaceSelectionAsync();
                break;
        }
    }

    private async Task TranslateSelectionAsync()
    {
        var settings = AppSettings.Shared.Data;
        var raw = await SelectionReader.SelectedTextAsync(settings.UseCopyFallback);
        if (!string.IsNullOrWhiteSpace(raw))
        {
            _windows.TranslateWindow.ShowTranslate(TextProcessor.Prepare(raw), TranslateMode.Selection);
        }
        else
        {
            _windows.TranslateWindow.ShowTranslate(
                "",
                TranslateMode.Input,
                translate: false,
                hint: "未获取到选中的文本，可直接输入");
        }
    }

    private void ClipboardTranslate()
    {
        var text = ClipboardService.ReadString() ?? "";
        if (string.IsNullOrWhiteSpace(text))
        {
            _windows.TranslateWindow.ShowTranslate("", TranslateMode.Clipboard, translate: false, hint: "剪贴板中没有文本");
        }
        else
        {
            _windows.TranslateWindow.ShowTranslate(TextProcessor.Prepare(text), TranslateMode.Clipboard);
        }
    }

    private async Task<string?> CaptureAndRecognizeAsync()
    {
        var tw = _windows.TranslateWindow;
        if (tw.IsVisible && !tw.ViewModel.Pinned)
        {
            tw.Hide();
            await Task.Delay(60);
        }

        using var bitmap = await ScreenshotOverlayWindow.CaptureRegionAsync();
        if (bitmap is null) return null;

        var s = AppSettings.Shared.Data;
        try
        {
            return await OcrService.RecognizeAsync(bitmap, s.OcrLanguages, s.OcrMergeParagraphs);
        }
        catch (Exception ex)
        {
            Toast.Show($"文字识别失败：{ex.Message}", "error");
            return null;
        }
    }

    private async Task ScreenshotTranslateAsync()
    {
        var text = await CaptureAndRecognizeAsync();
        if (text is null) return;

        if (string.IsNullOrWhiteSpace(text))
        {
            _windows.TranslateWindow.ShowTranslate("", TranslateMode.Screenshot, translate: false, hint: "没有识别到文字");
        }
        else
        {
            _windows.TranslateWindow.ShowTranslate(TextProcessor.Prepare(text), TranslateMode.Screenshot);
        }
    }

    private async Task SilentOcrAsync()
    {
        var text = await CaptureAndRecognizeAsync();
        if (text is null) return;

        var trimmed = text.Trim();
        if (string.IsNullOrEmpty(trimmed))
        {
            Toast.Show("没有识别到文字", "info");
            return;
        }

        ClipboardService.Copy(trimmed);
        if (AppSettings.Shared.Data.OcrShowHud)
        {
            Toast.Show($"已复制识别文字（{trimmed.Length} 字）", "ocr");
        }
    }

    private async Task ReplaceSelectionAsync()
    {
        var raw = await SelectionReader.SelectedTextAsync(allowCopyFallback: true);
        if (string.IsNullOrWhiteSpace(raw))
        {
            Toast.Show("没有选中文本", "info");
            return;
        }

        var services = AppSettings.Shared.EnabledServices;
        var service = services.FirstOrDefault(s => !s.ManualTrigger) ?? services.FirstOrDefault();
        if (service is null)
        {
            Toast.Show("没有可用的翻译服务", "warn");
            return;
        }

        var text = raw.Trim();
        var det = LanguageDetector.Detect(text);
        var s = AppSettings.Shared.Data;
        var to = LanguageExtensions.ResolveTarget(det, primary: s.PrimaryLanguage, secondary: s.SecondaryLanguage);
        var req = new TranslateRequest(text, Language.Auto, det, to, IsWord: false);

        Toast.Show($"正在用 {service.Name} 翻译…", "busy");
        try
        {
            var result = await _translator.TranslateAsync(service, req);
            if (string.IsNullOrEmpty(result)) throw new TranslateException("结果为空");
            await SelectionReader.ReplaceSelectionAsync(result);
            Toast.Show($"已替换为{to.DisplayName()}", "ok");
        }
        catch (Exception ex)
        {
            Toast.Show($"翻译失败：{ex.Message}", "error");
        }
    }
}
