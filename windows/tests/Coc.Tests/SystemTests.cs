using System.Drawing;
using System.Drawing.Imaging;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Platform.Capture;
using Coc.Platform.Hotkey;
using Coc.Platform.Selection;
using Xunit;

namespace Coc.Tests;

public sealed class SystemTests
{
    [Fact]
    public void OcrAssembleLinesAndParagraphs()
    {
        var lines = new List<RecognizedLine>
        {
            new("second line of para.", new NormalizedRect(0.1, 0.23, 0.5, 0.05)),
            new("First line of", new NormalizedRect(0.1, 0.15, 0.8, 0.05)),
            new("Next paragraph", new NormalizedRect(0.1, 0.45, 0.4, 0.05))
        };

        Assert.Equal("First line of second line of para.\nNext paragraph", OcrService.Assemble(lines, merge: true));
        Assert.Equal("First line of\nsecond line of para.\nNext paragraph", OcrService.Assemble(lines, merge: false));
    }

    [Fact]
    public void OcrCjkSeamlessJoinAndSameRowSpacing()
    {
        var cjkLines = new List<RecognizedLine>
        {
            new("第一行中文", new NormalizedRect(0.1, 0.15, 0.8, 0.05)),
            new("第二行继续", new NormalizedRect(0.1, 0.23, 0.5, 0.05))
        };
        Assert.Equal("第一行中文第二行继续", OcrService.Assemble(cjkLines, merge: true));
        Assert.Equal("今天天气不错", OcrService.CleanLineText("今 天 天 气 不 错"));

        var rowLines = new List<RecognizedLine>
        {
            new("Right", new NormalizedRect(0.6, 0.15, 0.2, 0.05)),
            new("Left", new NormalizedRect(0.1, 0.15, 0.2, 0.05))
        };
        Assert.Equal("Left  Right", OcrService.Assemble(rowLines, merge: true));
    }

    [Fact]
    public void TerminalAndEngineDetection()
    {
        Assert.True(AppInspector.IsTerminalProcessName("WindowsTerminal"));
        Assert.True(AppInspector.IsTerminalProcessName("wezterm-gui.exe"));
        Assert.True(AppInspector.IsTerminalProcessName("myterm"));
        Assert.False(AppInspector.IsTerminalProcessName("msedge"));
        Assert.False(AppInspector.IsTerminalProcessName(null));

        Assert.Equal(AppEngine.Electron, AppInspector.DetectEngine("Code.exe"));
        Assert.Equal(AppEngine.Chromium, AppInspector.DetectEngine("chrome"));
        Assert.Equal(AppEngine.Chromium, AppInspector.DetectEngine("msedge"));
        Assert.Equal(AppEngine.Native, AppInspector.DetectEngine("notepad"));
    }

    [Fact]
    public void KeyNamesFormatting()
    {
        Assert.Equal("Ctrl+Shift+C", KeyNames.FormatCombo(0x43, KeyModifiers.Control | KeyModifiers.Shift));
        Assert.Equal("Alt+D", KeyNames.FormatCombo(0x44, KeyModifiers.Alt));
        Assert.True(KeyNames.IsFunctionKey(0x70)); // F1
        Assert.False(KeyNames.IsFunctionKey(KeyNames.EscapeKeyCode));
        Assert.Equal(2, KeyNames.DeleteKeyCodes.Count);
    }

    [Fact]
    public async Task WinRtOcrRecognizesRenderedBitmap()
    {
        if (OcrService.AvailableLanguages().Count == 0) return;

        using var bmp = new Bitmap(640, 180, PixelFormat.Format32bppPArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.Clear(Color.White);
            g.TextRenderingHint = global::System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            using var font = new Font("Microsoft YaHei UI", 36, FontStyle.Bold, GraphicsUnit.Pixel);
            g.DrawString("你好世界 Hello", font, Brushes.Black, new PointF(30, 55));
        }

        var text = await OcrService.RecognizeAsync(bmp, [Language.ZhHans, Language.En], mergeParagraphs: true);
        Assert.Contains("你好", text);
    }
}
