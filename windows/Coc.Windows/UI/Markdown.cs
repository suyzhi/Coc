using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Navigation;

namespace Coc.UI;

/// <summary>轻量 Markdown 渲染（标题 / 代码块 / 行内代码 / 粗斜体 / 删除线 / 链接 / 引用 / 列表 / 分隔线）。</summary>
public static partial class MarkdownRenderer
{
    private static readonly FontFamily Mono = new("Cascadia Mono, Consolas, Microsoft YaHei UI");
    private static readonly Brush CodeBackground = new SolidColorBrush(Color.FromRgb(0xF1, 0xF3, 0xF6));
    private static readonly Brush Accent = new SolidColorBrush(Color.FromRgb(0x2F, 0x6B, 0xFF));
    private static readonly Brush QuoteBrush = new SolidColorBrush(Color.FromRgb(0xB6, 0xBC, 0xC4));

    static MarkdownRenderer()
    {
        CodeBackground.Freeze();
        Accent.Freeze();
        QuoteBrush.Freeze();
    }

    [GeneratedRegex(@"^(#{1,6})\s+(.*)$")]
    private static partial Regex HeadingRx();

    [GeneratedRegex(@"^\s*([-*_])(\s*\1){2,}\s*$")]
    private static partial Regex HrRx();

    [GeneratedRegex(@"^\s*>\s?(.*)$")]
    private static partial Regex QuoteRx();

    [GeneratedRegex(@"^\s*([-*+])\s+(.*)$")]
    private static partial Regex BulletRx();

    [GeneratedRegex(@"^\s*(\d+)[.)]\s+(.*)$")]
    private static partial Regex NumberRx();

    public static FlowDocument Render(string markdown, double fontSize, Brush foreground, bool streaming)
    {
        var doc = new FlowDocument
        {
            PagePadding = new Thickness(0),
            FontFamily = new FontFamily("Microsoft YaHei UI, Segoe UI"),
            FontSize = fontSize,
            Foreground = foreground,
            LineHeight = Math.Round(fontSize * 1.55, 1),
            TextAlignment = TextAlignment.Left,
            IsHyphenationEnabled = false,
        };

        var lines = (markdown ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
        List? currentList = null;
        var paragraph = new StringBuilder();

        void FlushParagraph()
        {
            if (paragraph.Length == 0) return;
            var p = NewParagraph();
            AppendInline(p.Inlines, paragraph.ToString(), foreground, fontSize);
            doc.Blocks.Add(p);
            paragraph.Clear();
            currentList = null;
        }

        Paragraph NewParagraph() => new() { Margin = new Thickness(0, 0, 0, fontSize * 0.45) };

        for (var i = 0; i < lines.Length; i++)
        {
            var line = lines[i];

            // 代码块
            if (line.TrimStart().StartsWith("```", StringComparison.Ordinal))
            {
                FlushParagraph();
                var sb = new StringBuilder();
                i++;
                while (i < lines.Length && !lines[i].TrimStart().StartsWith("```", StringComparison.Ordinal))
                {
                    sb.AppendLine(lines[i]);
                    i++;
                }
                doc.Blocks.Add(CodeBlock(sb.ToString().TrimEnd('\n', '\r'), fontSize, foreground));
                continue;
            }

            if (string.IsNullOrWhiteSpace(line))
            {
                FlushParagraph();
                continue;
            }

            var heading = HeadingRx().Match(line);
            if (heading.Success)
            {
                FlushParagraph();
                var level = heading.Groups[1].Value.Length;
                var scale = level switch { 1 => 1.45, 2 => 1.28, 3 => 1.15, 4 => 1.06, 5 => 1.0, _ => 0.96 };
                var p = new Paragraph { Margin = new Thickness(0, fontSize * 0.3, 0, fontSize * 0.4) };
                AppendInline(p.Inlines, heading.Groups[2].Value, foreground, fontSize * scale, bold: true);
                doc.Blocks.Add(p);
                continue;
            }

            if (HrRx().IsMatch(line))
            {
                FlushParagraph();
                doc.Blocks.Add(new Paragraph
                {
                    Margin = new Thickness(0, fontSize * 0.35, 0, fontSize * 0.5),
                    BorderBrush = QuoteBrush,
                    BorderThickness = new Thickness(0, 0, 0, 1),
                    FontSize = 1,
                });
                continue;
            }

            var quote = QuoteRx().Match(line);
            if (quote.Success)
            {
                FlushParagraph();
                var p = new Paragraph
                {
                    Margin = new Thickness(0, 0, 0, fontSize * 0.45),
                    Padding = new Thickness(10, 2, 0, 2),
                    BorderBrush = QuoteBrush,
                    BorderThickness = new Thickness(3, 0, 0, 0),
                    Foreground = new SolidColorBrush(Color.FromRgb(0x55, 0x5B, 0x62)),
                };
                AppendInline(p.Inlines, quote.Groups[1].Value, p.Foreground, fontSize);
                doc.Blocks.Add(p);
                continue;
            }

            var bullet = BulletRx().Match(line);
            var number = NumberRx().Match(line);
            if (bullet.Success || number.Success)
            {
                FlushParagraph();
                var ordered = number.Success;
                if (currentList is null || (ordered && currentList.MarkerStyle != TextMarkerStyle.Decimal)
                                        || (!ordered && currentList.MarkerStyle == TextMarkerStyle.Decimal))
                {
                    currentList = new List
                    {
                        MarkerStyle = ordered ? TextMarkerStyle.Decimal : TextMarkerStyle.Disc,
                        Margin = new Thickness(16, 0, 0, fontSize * 0.45),
                        Padding = new Thickness(0),
                    };
                    doc.Blocks.Add(currentList);
                }
                var item = new ListItem(new Paragraph { Margin = new Thickness(0, 0, 0, 2) });
                AppendInline(((Paragraph)item.Blocks.FirstBlock!).Inlines, ordered ? number.Groups[2].Value : bullet.Groups[2].Value, foreground, fontSize);
                currentList.ListItems.Add(item);
                continue;
            }

            if (paragraph.Length > 0) paragraph.Append('\n');
            paragraph.Append(line.TrimEnd());
        }
        FlushParagraph();

        if (streaming) AppendCaret(doc, foreground, fontSize);
        return doc;
    }

    private static Paragraph CodeBlock(string code, double fontSize, Brush foreground)
    {
        return new Paragraph(new Run(code) { FontFamily = Mono, FontSize = fontSize * 0.94 })
        {
            Background = CodeBackground,
            Padding = new Thickness(10, 7, 10, 7),
            Margin = new Thickness(0, 2, 0, fontSize * 0.55),
            Foreground = foreground,
        };
    }

    private static void AppendCaret(FlowDocument doc, Brush foreground, double fontSize)
    {
        if (doc.Blocks.LastBlock is Paragraph last)
        {
            last.Inlines.Add(new Run("▍") { Foreground = Accent, FontSize = fontSize });
            return;
        }
        var p = new Paragraph { Margin = new Thickness(0) };
        p.Inlines.Add(new Run("▍") { Foreground = Accent, FontSize = fontSize });
        doc.Blocks.Add(p);
    }

    private static void AppendInline(InlineCollection target, string text, Brush foreground, double fontSize, bool bold = false)
    {
        var buffer = new StringBuilder();

        void Add(Inline inline) => target.Add(inline);

        void Flush()
        {
            if (buffer.Length == 0) return;
            var run = new Run(buffer.ToString()) { Foreground = foreground };
            if (bold) run.FontWeight = FontWeights.SemiBold;
            Add(run);
            buffer.Clear();
        }

        var i = 0;
        while (i < text.Length)
        {
            var c = text[i];

            if (c == '`')
            {
                var end = text.IndexOf('`', i + 1);
                if (end > i)
                {
                    Flush();
                    Add(new Run(text[(i + 1)..end])
                    {
                        FontFamily = Mono,
                        FontSize = fontSize * 0.93,
                        Background = CodeBackground,
                        Foreground = foreground,
                    });
                    i = end + 1;
                    continue;
                }
            }

            if (c is '*' or '_')
            {
                var len = (i + 1 < text.Length && text[i + 1] == c) ? 2 : 1;
                var marker = new string(c, len);
                var end = text.IndexOf(marker, i + len, StringComparison.Ordinal);
                if (end > i)
                {
                    Flush();
                    var span = new Span();
                    if (len == 2) span.FontWeight = FontWeights.Bold; else span.FontStyle = FontStyles.Italic;
                    AppendInline(span.Inlines, text.Substring(i + len, end - i - len), foreground, fontSize, bold);
                    Add(span);
                    i = end + len;
                    continue;
                }
            }

            if (c == '~' && i + 1 < text.Length && text[i + 1] == '~')
            {
                var end = text.IndexOf("~~", i + 2, StringComparison.Ordinal);
                if (end > i)
                {
                    Flush();
                    Add(new Run(text.Substring(i + 2, end - i - 2))
                    {
                        TextDecorations = TextDecorations.Strikethrough,
                        Foreground = foreground,
                    });
                    i = end + 2;
                    continue;
                }
            }

            if (c == '[')
            {
                var close = text.IndexOf(']', i + 1);
                if (close > i && close + 1 < text.Length && text[close + 1] == '(')
                {
                    var paren = text.IndexOf(')', close + 2);
                    if (paren > close)
                    {
                        Flush();
                        var label = text.Substring(i + 1, close - i - 1);
                        var url = text.Substring(close + 2, paren - close - 2);
                        var hyperlink = new Hyperlink(new Run(label)) { Foreground = Accent, TextDecorations = null };
                        if (Uri.TryCreate(url, UriKind.Absolute, out var uri))
                        {
                            hyperlink.NavigateUri = uri;
                            hyperlink.RequestNavigate += OnNavigate;
                        }
                        Add(hyperlink);
                        i = paren + 1;
                        continue;
                    }
                }
            }

            if (c == '>' && i + 1 < text.Length && text[i + 1] == ' ')
            {
                buffer.Append(' ');
                i += 2;
                continue;
            }

            buffer.Append(c);
            i++;
        }
        Flush();
    }

    private static void OnNavigate(object sender, RequestNavigateEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo(e.Uri.AbsoluteUri) { UseShellExecute = true });
            e.Handled = true;
        }
        catch (Exception ex) { Core.Log.Warn("打开链接失败：" + ex.Message); }
    }
}

/// <summary>把 Markdown 渲染成只读 RichTextBox，支持选中复制；流式更新做了节流。</summary>
public sealed class MarkdownBox : RichTextBox
{
    public static readonly DependencyProperty MarkdownProperty = DependencyProperty.Register(
        nameof(Markdown), typeof(string), typeof(MarkdownBox),
        new PropertyMetadata("", OnMarkdownChanged));

    public static readonly DependencyProperty StreamingProperty = DependencyProperty.Register(
        nameof(Streaming), typeof(bool), typeof(MarkdownBox),
        new PropertyMetadata(false, OnMarkdownChanged));

    private System.Windows.Threading.DispatcherTimer? _timer;
    private string _rendered = "\u0000";

    public string Markdown
    {
        get => (string)GetValue(MarkdownProperty);
        set => SetValue(MarkdownProperty, value);
    }

    public bool Streaming
    {
        get => (bool)GetValue(StreamingProperty);
        set => SetValue(StreamingProperty, value);
    }

    public MarkdownBox()
    {
        IsReadOnly = true;
        IsReadOnlyCaretVisible = false;
        IsDocumentEnabled = true;
        BorderThickness = new Thickness(0);
        Background = Brushes.Transparent;
        Padding = new Thickness(0);
        Margin = new Thickness(0);
        Focusable = true;
        IsTabStop = false;
        ScrollViewer.SetVerticalScrollBarVisibility(this, ScrollBarVisibility.Disabled);
        ScrollViewer.SetHorizontalScrollBarVisibility(this, ScrollBarVisibility.Disabled);
        Document = new FlowDocument();
    }

    private static void OnMarkdownChanged(DependencyObject d, DependencyPropertyChangedEventArgs e)
    {
        if (d is MarkdownBox box) box.ScheduleRender();
    }

    private void ScheduleRender()
    {
        if (_timer is null)
        {
            _timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(70) };
            _timer.Tick += (_, _) =>
            {
                _timer!.Stop();
                RenderNow();
            };
        }
        _timer.Stop();
        _timer.Start();
    }

    private void RenderNow()
    {
        var text = Markdown ?? "";
        var key = text + (Streaming ? "\u0001" : "");
        if (key == _rendered) return;
        _rendered = key;
        var fg = Foreground ?? Brushes.Black;
        Document = MarkdownRenderer.Render(text, FontSize, fg, Streaming);
    }

    protected override void OnPropertyChanged(DependencyPropertyChangedEventArgs e)
    {
        base.OnPropertyChanged(e);
        if (e.Property == ForegroundProperty || e.Property == FontSizeProperty)
        {
            _rendered = "\u0000";
            ScheduleRender();
        }
    }
}
