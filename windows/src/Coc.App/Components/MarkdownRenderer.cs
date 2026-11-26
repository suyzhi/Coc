using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;

namespace Coc.App.Components;

/// <summary>
/// 轻量级 Markdown 渲染器：将标题、列表、粗体、斜体、行内代码与代码块转换为可选择的 WPF FlowDocument。
/// </summary>
public static partial class MarkdownRenderer
{
    [GeneratedRegex(@"^\s{0,3}(#{1,6})\s+(.*)$")]
    private static partial Regex HeadingRegex();

    [GeneratedRegex(@"^(\s*)[-*+]\s+(.*)$")]
    private static partial Regex BulletRegex();

    [GeneratedRegex(@"(\*\*[^*\n]+\*\*|`[^`\n]+`|\*[^*\n]+\*)")]
    private static partial Regex InlineTokenRegex();

    /// <summary>纯文本预处理（标题转加粗、无序列表统一为圆点），便于测试与复用。</summary>
    public static string Preprocess(string text)
    {
        var lines = text.Replace("\r\n", "\n").Split('\n');
        for (var i = 0; i < lines.Length; i++)
        {
            var line = lines[i];
            var hm = HeadingRegex().Match(line);
            if (hm.Success)
            {
                lines[i] = "**" + hm.Groups[2].Value + "**";
                continue;
            }
            var bm = BulletRegex().Match(line);
            if (bm.Success)
            {
                lines[i] = bm.Groups[1].Value + "• " + bm.Groups[2].Value;
            }
        }
        return string.Join("\n", lines);
    }

    public static FlowDocument BuildDocument(
        string text,
        bool markdown,
        double fontSize,
        FontWeight baseWeight,
        Brush foreground,
        Brush accentBrush,
        Brush codeBgBrush,
        bool streaming = false)
    {
        var doc = new FlowDocument
        {
            PagePadding = new Thickness(0),
            FontFamily = new FontFamily("Segoe UI Variable Text, Microsoft YaHei UI, Segoe UI"),
            FontSize = fontSize,
            FontWeight = baseWeight,
            Foreground = foreground,
            LineHeight = fontSize * 1.52,
            LineStackingStrategy = LineStackingStrategy.BlockLineHeight
        };

        if (!markdown)
        {
            var p = new Paragraph { Margin = new Thickness(0) };
            p.Inlines.Add(new Run(text));
            if (streaming) AppendCaret(p, accentBrush);
            doc.Blocks.Add(p);
            return doc;
        }

        var normalized = text.Replace("\r\n", "\n");
        var lines = normalized.Split('\n');
        var inCodeBlock = false;
        var codeLines = new List<string>();
        Paragraph? lastParagraph = null;

        for (var i = 0; i < lines.Length; i++)
        {
            var line = lines[i];
            if (line.TrimStart().StartsWith("```", StringComparison.Ordinal))
            {
                if (!inCodeBlock)
                {
                    inCodeBlock = true;
                    codeLines.Clear();
                }
                else
                {
                    inCodeBlock = false;
                    lastParagraph = AddCodeBlock(doc, string.Join("\n", codeLines), fontSize, foreground, codeBgBrush);
                    codeLines.Clear();
                }
                continue;
            }

            if (inCodeBlock)
            {
                codeLines.Add(line);
                continue;
            }

            var p = new Paragraph { Margin = new Thickness(0, 0, 0, i == lines.Length - 1 ? 0 : 3) };
            var hm = HeadingRegex().Match(line);
            if (hm.Success)
            {
                var level = hm.Groups[1].Length;
                p.FontWeight = FontWeights.SemiBold;
                p.FontSize = level <= 2 ? fontSize + 1.5 : fontSize + 0.5;
                p.Margin = new Thickness(0, i == 0 ? 0 : 4, 0, 3);
                AppendInlineMarkdown(p, hm.Groups[2].Value, fontSize, codeBgBrush);
            }
            else
            {
                var bm = BulletRegex().Match(line);
                var content = bm.Success ? bm.Groups[1].Value + "• " + bm.Groups[2].Value : line;
                if (content.StartsWith("> ", StringComparison.Ordinal))
                {
                    p.Padding = new Thickness(10, 2, 0, 2);
                    p.BorderThickness = new Thickness(2.5, 0, 0, 0);
                    p.BorderBrush = accentBrush;
                    content = content[2..];
                }
                AppendInlineMarkdown(p, content, fontSize, codeBgBrush);
            }

            doc.Blocks.Add(p);
            lastParagraph = p;
        }

        if (inCodeBlock && codeLines.Count > 0)
        {
            lastParagraph = AddCodeBlock(doc, string.Join("\n", codeLines), fontSize, foreground, codeBgBrush);
        }

        if (streaming)
        {
            if (lastParagraph is null)
            {
                lastParagraph = new Paragraph { Margin = new Thickness(0) };
                doc.Blocks.Add(lastParagraph);
            }
            AppendCaret(lastParagraph, accentBrush);
        }

        return doc;
    }

    private static Paragraph AddCodeBlock(FlowDocument doc, string code, double fontSize, Brush fg, Brush codeBg)
    {
        var p = new Paragraph
        {
            Margin = new Thickness(0, 4, 0, 6),
            Padding = new Thickness(10, 7, 10, 7),
            Background = codeBg,
            FontFamily = new FontFamily("Cascadia Code, Consolas, Courier New"),
            FontSize = Math.Max(11, fontSize - 1.5),
            Foreground = fg
        };
        p.Inlines.Add(new Run(code));
        doc.Blocks.Add(p);
        return p;
    }

    private static void AppendInlineMarkdown(Paragraph p, string text, double fontSize, Brush codeBg)
    {
        var lastIndex = 0;
        foreach (Match m in InlineTokenRegex().Matches(text))
        {
            if (m.Index > lastIndex)
            {
                p.Inlines.Add(new Run(text[lastIndex..m.Index]));
            }

            var token = m.Value;
            if (token.StartsWith("**", StringComparison.Ordinal) && token.EndsWith("**", StringComparison.Ordinal) && token.Length > 4)
            {
                p.Inlines.Add(new Run(token[2..^2]) { FontWeight = FontWeights.SemiBold });
            }
            else if (token.StartsWith('`') && token.EndsWith('`') && token.Length > 2)
            {
                p.Inlines.Add(new Run($" {token[1..^1]} ")
                {
                    FontFamily = new FontFamily("Cascadia Code, Consolas, Courier New"),
                    FontSize = Math.Max(11, fontSize - 1),
                    Background = codeBg
                });
            }
            else if (token.StartsWith('*') && token.EndsWith('*') && token.Length > 2)
            {
                p.Inlines.Add(new Run(token[1..^1]) { FontStyle = FontStyles.Italic });
            }
            else
            {
                p.Inlines.Add(new Run(token));
            }
            lastIndex = m.Index + m.Length;
        }

        if (lastIndex < text.Length)
        {
            p.Inlines.Add(new Run(text[lastIndex..]));
        }
    }

    private static void AppendCaret(Paragraph p, Brush accentBrush)
    {
        p.Inlines.Add(new Run(" ▍")
        {
            Foreground = accentBrush,
            FontWeight = FontWeights.Bold
        });
    }
}
