using System.Text;
using System.Text.RegularExpressions;
using Coc.Core;

namespace Coc.Services;

public static partial class TextProcessor
{
    /// <summary>按设置对原文做预处理。</summary>
    public static string Prepare(string raw)
    {
        var s = AppSettings.Shared.Data;
        var text = raw;
        if (s.TrimWhitespace) text = text.Trim();
        if (s.SplitIdentifiers) text = SplitIdentifier(text);
        if (s.MergeLineBreaks) text = MergeLines(text);
        return text;
    }

    [GeneratedRegex(@"^[A-Za-z][A-Za-z0-9]*([_-][A-Za-z0-9]+)+$|^[a-z]+([A-Z][a-z0-9]*)+$|^[A-Z][a-z0-9]+([A-Z][a-z0-9]*)+$")]
    private static partial Regex IdentifierRegex();

    [GeneratedRegex(@"([a-z0-9])([A-Z])")]
    private static partial Regex CamelRegex();

    [GeneratedRegex(@"([A-Z]+)([A-Z][a-z])")]
    private static partial Regex AcronymRegex();

    [GeneratedRegex(@"
s*
")]
    private static partial Regex ParagraphSplit();

    [GeneratedRegex(@"[.!?。！？:：;；]$")]
    private static partial Regex SentenceEnd();

    /// <summary>单个代码标识符（camelCase / snake_case / kebab-case）拆成单词，便于翻译。</summary>
    public static string SplitIdentifier(string text)
    {
        if (string.IsNullOrEmpty(text) || text.Length > 80 || !IdentifierRegex().IsMatch(text)) return text;
        var outText = text.Replace('_', ' ').Replace('-', ' ');
        outText = CamelRegex().Replace(outText, "$1 $2");
        outText = AcronymRegex().Replace(outText, "$1 $2");
        return outText.ToLowerInvariant();
    }

    /// <summary>合并段落内的硬换行（PDF 复制的文本常见），保留空行分段。</summary>
    public static string MergeLines(string text)
    {
        var paragraphs = ParagraphSplit().Split(text);
        var parts = new List<string>();
        foreach (var para in paragraphs)
        {
            var lines = para.Split('\n', StringSplitOptions.RemoveEmptyEntries)
                            .Select(l => l.Trim()).ToList();
            var sb = new StringBuilder();
            foreach (var line in lines)
            {
                if (sb.Length == 0) { sb.Append(line); continue; }
                if (sb[^1] == '-' && line.Length > 0 && char.IsLower(line[0]))
                {
                    sb.Length -= 1;                       // 连字符断词
                    sb.Append(line);
                }
                else if (IsCjk(sb[^1]) || (line.Length > 0 && IsCjk(line[0])))
                {
                    sb.Append(line);
                }
                else
                {
                    sb.Append(' ').Append(line);
                }
            }
            parts.Add(sb.ToString());
        }
        return string.Join("\n\n", parts);
    }

    public static bool IsCjk(char? c)
    {
        if (c is null) return false;
        int v = c.Value;
        return v is >= 0x3000 and <= 0x9FFF || v is >= 0xAC00 and <= 0xD7AF || v is >= 0xFF00 and <= 0xFFEF;
    }

    /// <summary>判断是否为单词或短语（用于切换「词典」提示词）。</summary>
    public static bool IsWordLike(string text)
    {
        var t = text.Trim();
        if (t.Length == 0 || t.Contains('\n')) return false;
        if (t.Any(c => IsCjk(c))) return t.Length <= 4;
        var words = t.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return words.Length <= 3 && t.Length <= 40 && !SentenceEnd().IsMatch(t);
    }
}
