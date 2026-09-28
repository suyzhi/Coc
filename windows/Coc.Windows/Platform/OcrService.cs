using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Coc.Core;
using Coc.Services;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;
using Windows.Security.Cryptography;

namespace Coc.Platform;

/// <summary>
/// 截图 OCR。macOS 版用 Vision，这里用系统内置的 Windows.Media.Ocr（离线、免 Key）。
/// </summary>
public static partial class OcrService
{
    public static string AvailableLanguages()
    {
        try
        {
            return string.Join("、", OcrEngine.AvailableRecognizerLanguages.Select(l => l.LanguageTag));
        }
        catch { return "（无法枚举）"; }
    }

    public static async Task<string> RecognizeAsync(Bitmap source, IList<Language> languages, bool mergeParagraphs)
    {
        var engine = ResolveEngine(languages)
                     ?? throw new TranslateException(
                         "系统没有可用的 OCR 语言包。已安装：" + AvailableLanguages()
                         + "。可在「设置 → 时间和语言 → 语言和区域」里添加语言的可选功能（光学字符识别）。");

        // 先把四周纯色留白裁掉，识别率和版面判断都会更稳
        var bmp = ScreenCapture.TrimUniformBorder(source);
        var sb = ToSoftwareBitmap(bmp);
        var result = await engine.RecognizeAsync(sb);
        return Assemble(result, bmp.Width, mergeParagraphs);
    }

    private static OcrEngine? ResolveEngine(IList<Language> languages)
    {
        foreach (var lang in languages)
        {
            var code = lang.OcrCode();
            if (code is null) continue;
            try
            {
                var l = new Windows.Globalization.Language(code);

                if (OcrEngine.IsLanguageSupported(l))
                {
                    var engine = OcrEngine.TryCreateFromLanguage(l);
                    if (engine is not null) return engine;
                }
            }
            catch (Exception ex) { Log.Warn($"OCR 语言 {code} 不可用：{ex.Message}"); }
        }
        try
        {
            var fallback = OcrEngine.TryCreateFromUserProfileLanguages();
            if (fallback is not null) return fallback;
            return OcrEngine.AvailableRecognizerLanguages.Count > 0
                ? OcrEngine.TryCreateFromLanguage(OcrEngine.AvailableRecognizerLanguages[0])
                : null;
        }
        catch { return null; }
    }

    private static SoftwareBitmap ToSoftwareBitmap(Bitmap bmp)
    {
        var rect = new Rectangle(0, 0, bmp.Width, bmp.Height);
        var data = bmp.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        try
        {
            var stride = Math.Abs(data.Stride);
            var bytes = new byte[stride * bmp.Height];
            Marshal.Copy(data.Scan0, bytes, 0, bytes.Length);
            var buffer = CryptographicBuffer.CreateFromByteArray(bytes);
            return SoftwareBitmap.CreateCopyFromBuffer(buffer, BitmapPixelFormat.Bgra8, bmp.Width, bmp.Height, BitmapAlphaMode.Premultiplied);
        }
        finally { bmp.UnlockBits(data); }
    }

    [GeneratedRegex(@"[.!?。！？:：;；]$")]
    private static partial Regex SentenceEnd();

    /// <summary>按从上到下的阅读顺序拼接；可选把同一段落的行合并。</summary>
    private static string Assemble(OcrResult result, int imageWidth, bool merge)
    {
        var lines = new List<(string Text, RectangleF Box)>();
        foreach (var line in result.Lines)
        {
            var text = line.Text;
            if (string.IsNullOrWhiteSpace(text)) continue;
            double l = double.MaxValue, t = double.MaxValue, r = double.MinValue, b = double.MinValue;
            var any = false;
            foreach (var word in line.Words)
            {
                var wr = word.BoundingRect;
                l = Math.Min(l, wr.X); t = Math.Min(t, wr.Y);
                r = Math.Max(r, wr.X + wr.Width); b = Math.Max(b, wr.Y + wr.Height);
                any = true;
            }
            if (!any) { l = 0; t = 0; r = imageWidth; b = 0; }
            lines.Add((text, new RectangleF((float)l, (float)t, (float)Math.Max(0, r - l), (float)Math.Max(1, b - t))));
        }
        if (lines.Count == 0) return "";

        // 按行中心 y 排序，同一行内按 x 排序
        lines.Sort((a, b) =>
        {
            var dy = a.Box.Y - b.Box.Y;
            if (Math.Abs(dy) < Math.Min(a.Box.Height, b.Box.Height) * 0.5f) return a.Box.X.CompareTo(b.Box.X);
            return dy.CompareTo(0f);
        });

        if (!merge) return string.Join("\n", lines.Select(x => x.Text));

        var avgHeight = lines.Average(x => x.Box.Height);
        var maxRight = lines.Max(x => x.Box.X + x.Box.Width);
        var sb = new StringBuilder(lines[0].Text);
        for (var i = 1; i < lines.Count; i++)
        {
            var prev = lines[i - 1];
            var cur = lines[i];
            var gap = cur.Box.Y - (prev.Box.Y + prev.Box.Height);
            var sameRow = Math.Abs((prev.Box.Y + prev.Box.Height / 2) - (cur.Box.Y + cur.Box.Height / 2)) < avgHeight * 0.5f;
            var prevEndsSentence = SentenceEnd().IsMatch(prev.Text);
            var indentChanged = imageWidth > 0 && Math.Abs(prev.Box.X - cur.Box.X) > 0.05f * imageWidth;
            var prevRight = prev.Box.X + prev.Box.Width;
            var newParagraph = gap > avgHeight * 0.8f || (prevEndsSentence && (indentChanged || prevRight < 0.8f * maxRight));

            if (sameRow)
            {
                sb.Append("  ").Append(cur.Text);
            }
            else if (newParagraph)
            {
                sb.Append('\n').Append(cur.Text);
            }
            else if (TextProcessor.IsCjk(sb.Length > 0 ? sb[^1] : (char?)null) || TextProcessor.IsCjk(cur.Text.Length > 0 ? cur.Text[0] : (char?)null))
            {
                sb.Append(cur.Text);
            }
            else if (sb.Length > 0 && sb[^1] == '-')
            {
                sb.Length -= 1;
                sb.Append(cur.Text);
            }
            else
            {
                sb.Append(' ').Append(cur.Text);
            }
        }
        return sb.ToString();
    }
}
