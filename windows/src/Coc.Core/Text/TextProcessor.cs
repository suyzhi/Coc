using System.Text;
using System.Text.RegularExpressions;
using Coc.Core.Storage;

namespace Coc.Core.Text;

public static partial class TextProcessor
{
    [GeneratedRegex(@"^[A-Za-z][A-Za-z0-9]*([_\-][A-Za-z0-9]+)+$|^[a-z]+([A-Z][a-z0-9]*)+$|^[A-Z][a-z0-9]+([A-Z][a-z0-9]*)+$")]
    private static partial Regex IdentifierRegex();

    [GeneratedRegex(@"([a-z0-9])([A-Z])")]
    private static partial Regex CamelSplit1();

    [GeneratedRegex(@"([A-Z]+)([A-Z][a-z])")]
    private static partial Regex CamelSplit2();

    [GeneratedRegex(@"\n[ \t]*\n")]
    private static partial Regex BlankLineRegex();

    [GeneratedRegex(@"[.!?。！？]$")]
    private static partial Regex SentenceEndRegex();

    /// <summary>按指定选项对原文做预处理（纯函数，便于测试）。</summary>
    public static string Prepare(string raw, bool trimWhitespace, bool splitIdentifiers, bool mergeLineBreaks)
    {
        var text = raw.Replace("\r\n", "\n").Replace('\r', '\n');
        if (trimWhitespace) text = text.Trim();
        if (splitIdentifiers) text = SplitIdentifier(text);
        if (mergeLineBreaks) text = MergeLines(text);
        return text;
    }

    public static string Prepare(string raw, SettingsData settings) =>
        Prepare(raw, settings.TrimWhitespace, settings.SplitIdentifiers, settings.MergeLineBreaks);

    public static string Prepare(string raw) =>
        Prepare(raw, AppSettings.Shared.Data);

    /// <summary>单个代码标识符（camelCase / snake_case / kebab-case）拆成单词，便于翻译。</summary>
    public static string SplitIdentifier(string text)
    {
        if (string.IsNullOrEmpty(text) || text.Length > 80 || !IdentifierRegex().IsMatch(text))
            return text;

        var result = text.Replace('_', ' ').Replace('-', ' ');
        result = CamelSplit1().Replace(result, "$1 $2");
        result = CamelSplit2().Replace(result, "$1 $2");
        return result.ToLowerInvariant();
    }

    /// <summary>合并段落内的硬换行（PDF 复制的文本常见），保留空行分段。</summary>
    public static string MergeLines(string text)
    {
        var normalized = text.Replace("\r\n", "\n").Replace('\r', '\n');
        var paragraphs = BlankLineRegex().Split(normalized);
        var merged = new List<string>(paragraphs.Length);

        foreach (var para in paragraphs)
        {
            var lines = para.Split('\n', StringSplitOptions.RemoveEmptyEntries)
                .Select(l => l.Trim(' ', '\t'))
                .Where(l => l.Length > 0);

            var sb = new StringBuilder();
            foreach (var line in lines)
            {
                if (sb.Length == 0)
                {
                    sb.Append(line);
                    continue;
                }

                var lastChar = sb[^1];
                var firstChar = line[0];
                if (lastChar == '-' && char.IsLower(firstChar))
                {
                    sb.Length -= 1;
                    sb.Append(line);
                }
                else if (IsCJK(lastChar) || IsCJK(firstChar))
                {
                    sb.Append(line);
                }
                else
                {
                    sb.Append(' ').Append(line);
                }
            }
            merged.Add(sb.ToString());
        }

        return string.Join("\n\n", merged);
    }

    public static bool IsCJK(char? c)
    {
        if (c is null) return false;
        var v = (int)c.Value;
        return (v >= 0x3000 && v <= 0x9FFF)
            || (v >= 0xAC00 && v <= 0xD7AF)
            || (v >= 0xFF00 && v <= 0xFFEF);
    }

    /// <summary>判断是否为单词或短语（用于切换「词典」提示词）。</summary>
    public static bool IsWordLike(string text)
    {
        var t = text.Trim();
        if (string.IsNullOrEmpty(t) || t.Contains('\n') || t.Contains('\r')) return false;
        if (t.Any(ch => IsCJK(ch)))
        {
            return t.Length <= 4;
        }
        var words = t.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        return words.Length <= 3 && t.Length <= 40 && !SentenceEndRegex().IsMatch(t);
    }
}
