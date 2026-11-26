using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Coc.Core.Languages;
using Coc.Core.Text;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;
using Windows.Security.Cryptography;

namespace Coc.Platform.Capture;

/// <summary>归一化矩形（原点在左上角，范围 0..1）。</summary>
public readonly record struct NormalizedRect(double X, double Y, double Width, double Height)
{
    public double Left => X;
    public double Top => Y;
    public double Right => X + Width;
    public double Bottom => Y + Height;
    public double MidY => Y + Height * 0.5;
}

public sealed record RecognizedLine(string Text, NormalizedRect Box);

public static partial class OcrService
{
    [GeneratedRegex(@"[.!?。！？:：;；]$")]
    private static partial Regex SentenceEndRegex();

    // Windows OCR 在识别中文/日文时会在字间插入多余空格，此处清理相邻 CJK 字符间的空格
    [GeneratedRegex(@"(?<=[\u3000-\u9FFF\uAC00-\uD7AF\uFF00-\uFFEF])\s+(?=[\u3000-\u9FFF\uAC00-\uD7AF\uFF00-\uFFEF])")]
    private static partial Regex CjkInnerSpaceRegex();

    public static IReadOnlyList<(string Tag, string DisplayName)> AvailableLanguages()
    {
        try
        {
            return OcrEngine.AvailableRecognizerLanguages
                .Select(l => (l.LanguageTag, l.DisplayName))
                .ToList();
        }
        catch
        {
            return [];
        }
    }

    public static async Task<string> RecognizeAsync(
        Bitmap bitmap,
        IReadOnlyList<Language> preferredLanguages,
        bool mergeParagraphs)
    {
        var engine = CreateBestEngine(preferredLanguages)
            ?? throw new InvalidOperationException("系统未安装可用的 Windows OCR 语言包，请在「Windows 设置 → 时间和语言 → 语言」中安装对应语言包");

        // Windows OCR 对极小图片识别率较低，若高度 < 80px 则适度放大 2x
        Bitmap working = bitmap;
        var ownsWorking = false;
        if (bitmap.Width < 120 || bitmap.Height < 80)
        {
            var scale = 2;
            working = new Bitmap(bitmap.Width * scale, bitmap.Height * scale, PixelFormat.Format32bppPArgb);
            using var g = Graphics.FromImage(working);
            g.InterpolationMode = global::System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            g.DrawImage(bitmap, 0, 0, working.Width, working.Height);
            ownsWorking = true;
        }

        try
        {
            using var softwareBitmap = ToSoftwareBitmap(working);
            var ocrResult = await engine.RecognizeAsync(softwareBitmap);

            double imgW = Math.Max(1, working.Width);
            double imgH = Math.Max(1, working.Height);
            var lines = new List<RecognizedLine>(ocrResult.Lines.Count);

            foreach (var line in ocrResult.Lines)
            {
                var cleanedText = CleanLineText(line.Text);
                if (string.IsNullOrWhiteSpace(cleanedText)) continue;

                double minX = double.MaxValue, minY = double.MaxValue;
                double maxX = double.MinValue, maxY = double.MinValue;
                foreach (var w in line.Words)
                {
                    var r = w.BoundingRect;
                    if (r.X < minX) minX = r.X;
                    if (r.Y < minY) minY = r.Y;
                    if (r.X + r.Width > maxX) maxX = r.X + r.Width;
                    if (r.Y + r.Height > maxY) maxY = r.Y + r.Height;
                }
                if (minX > maxX || minY > maxY) continue;

                var box = new NormalizedRect(
                    minX / imgW,
                    minY / imgH,
                    Math.Max(0.001, (maxX - minX) / imgW),
                    Math.Max(0.001, (maxY - minY) / imgH));

                lines.Add(new RecognizedLine(cleanedText, box));
            }

            return Assemble(lines, mergeParagraphs);
        }
        finally
        {
            if (ownsWorking) working.Dispose();
        }
    }

    public static string CleanLineText(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";
        return CjkInnerSpaceRegex().Replace(text.Trim(), "");
    }

    private static OcrEngine? CreateBestEngine(IReadOnlyList<Language> preferred)
    {
        var installed = OcrEngine.AvailableRecognizerLanguages;
        foreach (var lang in preferred)
        {
            var code = lang.OcrCode();
            if (string.IsNullOrEmpty(code)) continue;

            var prefix = code.Split('-')[0];
            var match = installed.FirstOrDefault(l =>
                    l.LanguageTag.Equals(code, StringComparison.OrdinalIgnoreCase) ||
                    l.LanguageTag.StartsWith(code + "-", StringComparison.OrdinalIgnoreCase))
                ?? installed.FirstOrDefault(l =>
                    l.LanguageTag.StartsWith(prefix + "-", StringComparison.OrdinalIgnoreCase) ||
                    l.LanguageTag.Equals(prefix, StringComparison.OrdinalIgnoreCase));

            if (match is not null)
            {
                var eng = OcrEngine.TryCreateFromLanguage(match);
                if (eng is not null) return eng;
            }
        }

        var profile = OcrEngine.TryCreateFromUserProfileLanguages();
        if (profile is not null) return profile;

        var first = installed.FirstOrDefault();
        return first is not null ? OcrEngine.TryCreateFromLanguage(first) : null;
    }

    private static SoftwareBitmap ToSoftwareBitmap(Bitmap source)
    {
        Bitmap bgra = source.PixelFormat == PixelFormat.Format32bppPArgb ||
                      source.PixelFormat == PixelFormat.Format32bppArgb
            ? source
            : source.Clone(new Rectangle(0, 0, source.Width, source.Height), PixelFormat.Format32bppPArgb);
        var owns = !ReferenceEquals(bgra, source);

        try
        {
            var rect = new Rectangle(0, 0, bgra.Width, bgra.Height);
            var data = bgra.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try
            {
                var byteCount = Math.Abs(data.Stride) * data.Height;
                var bytes = new byte[byteCount];
                Marshal.Copy(data.Scan0, bytes, 0, byteCount);

                // 若 stride 与 width*4 存在行对齐填充，压缩为紧凑 BGRA8 缓冲
                var tightStride = bgra.Width * 4;
                if (Math.Abs(data.Stride) != tightStride)
                {
                    var tight = new byte[tightStride * bgra.Height];
                    for (var y = 0; y < bgra.Height; y++)
                    {
                        Buffer.BlockCopy(bytes, y * Math.Abs(data.Stride), tight, y * tightStride, tightStride);
                    }
                    bytes = tight;
                }

                var buffer = CryptographicBuffer.CreateFromByteArray(bytes);
                return SoftwareBitmap.CreateCopyFromBuffer(buffer, BitmapPixelFormat.Bgra8, bgra.Width, bgra.Height, BitmapAlphaMode.Premultiplied);
            }
            finally
            {
                bgra.UnlockBits(data);
            }
        }
        finally
        {
            if (owns) bgra.Dispose();
        }
    }

    /// <summary>按从上到下、从左到右阅读顺序拼接；可选把同一段落的多行智能合并。</summary>
    public static string Assemble(IReadOnlyList<RecognizedLine> lines, bool merge)
    {
        if (lines.Count == 0) return "";

        var sorted = lines.ToList();
        sorted.Sort((a, b) =>
        {
            if (Math.Abs(a.Box.MidY - b.Box.MidY) < Math.Min(a.Box.Height, b.Box.Height) * 0.5)
                return a.Box.Left.CompareTo(b.Box.Left);
            return a.Box.MidY.CompareTo(b.Box.MidY);
        });

        if (!merge) return string.Join("\n", sorted.Select(l => l.Text));

        var avgHeight = sorted.Average(l => l.Box.Height);
        var maxRight = sorted.Max(l => l.Box.Right);
        var sb = new StringBuilder(sorted[0].Text);

        for (var i = 1; i < sorted.Count; i++)
        {
            var prev = sorted[i - 1];
            var cur = sorted[i];
            var gap = cur.Box.Top - prev.Box.Bottom;
            var sameRow = Math.Abs(prev.Box.MidY - cur.Box.MidY) < avgHeight * 0.5;
            var prevEndsSentence = SentenceEndRegex().IsMatch(prev.Text);
            var indentChanged = Math.Abs(prev.Box.Left - cur.Box.Left) > 0.05;
            var newParagraph = gap > avgHeight * 0.8 ||
                               (prevEndsSentence && (indentChanged || prev.Box.Right < 0.8 * maxRight));

            if (sameRow)
            {
                sb.Append("  ").Append(cur.Text);
            }
            else if (newParagraph)
            {
                sb.Append('\n').Append(cur.Text);
            }
            else if (sb.Length > 0 && (TextProcessor.IsCJK(sb[^1]) || (cur.Text.Length > 0 && TextProcessor.IsCJK(cur.Text[0]))))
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
