using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Coc.Services.Networking;

public static partial class HttpClientHelper
{
    [GeneratedRegex(@"/v\d+(beta)?$")]
    private static partial Regex VersionPathSuffixRegex();

    public static HttpClient SharedClient { get; } = CreateDefaultClient();

    public static HttpClient CreateDefaultClient()
    {
        var handler = new SocketsHttpHandler
        {
            UseProxy = true,
            Proxy = WebRequest.GetSystemWebProxy(),
            AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate | DecompressionMethods.Brotli,
            ConnectTimeout = TimeSpan.FromSeconds(15),
            PooledConnectionLifetime = TimeSpan.FromMinutes(5)
        };
        return new HttpClient(handler)
        {
            Timeout = TimeSpan.FromSeconds(180)
        };
    }

    public static async Task CheckStatusAsync(HttpResponseMessage response, CancellationToken ct)
    {
        if (response.IsSuccessStatusCode) return;
        string body;
        try
        {
            body = await response.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            if (body.Length > 20000) body = body[..20000];
        }
        catch
        {
            body = response.ReasonPhrase ?? "";
        }
        throw new TranslateException($"HTTP {(int)response.StatusCode}：{ExtractErrorMessage(body)}");
    }

    public static string ExtractErrorMessage(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "未知错误";
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            if (root.ValueKind == JsonValueKind.Object)
            {
                if (root.TryGetProperty("error", out var err))
                {
                    if (err.ValueKind == JsonValueKind.Object &&
                        err.TryGetProperty("message", out var errMsg) &&
                        errMsg.ValueKind == JsonValueKind.String)
                    {
                        return errMsg.GetString() ?? text;
                    }
                    if (err.ValueKind == JsonValueKind.String)
                    {
                        return err.GetString() ?? text;
                    }
                }
                if (root.TryGetProperty("message", out var msg) && msg.ValueKind == JsonValueKind.String)
                {
                    return msg.GetString() ?? text;
                }
            }
        }
        catch
        {
        }
        var trimmed = text.Trim();
        if (trimmed.StartsWith('<') && (trimmed.Contains("<html", StringComparison.OrdinalIgnoreCase) || trimmed.Contains("<!doctype", StringComparison.OrdinalIgnoreCase)))
        {
            var titleMatch = Regex.Match(trimmed, @"<title[^>]*>(.*?)</title>", RegexOptions.IgnoreCase | RegexOptions.Singleline);
            var title = titleMatch.Success ? titleMatch.Groups[1].Value.Trim() : "";
            return string.IsNullOrEmpty(title) ? "服务端返回异常页面（可能触发频率限制或网络拦截）" : $"服务端拒绝请求（{title}，可能触发频率限制或需代理）";
        }
        return text.Length > 300 ? text[..300] : text;
    }

    /// <summary>拼接 baseURL 与路径；若用户已填写完整路径则直接使用。</summary>
    public static Uri ResolveEndpoint(string? baseUrl, string defaultBase, string path)
    {
        var b = (baseUrl ?? "").Trim();
        if (string.IsNullOrEmpty(b)) b = defaultBase;
        b = b.TrimEnd('/');

        string full;
        if (b.EndsWith(path, StringComparison.Ordinal) ||
            b.EndsWith("/completions", StringComparison.Ordinal) ||
            b.EndsWith("/messages", StringComparison.Ordinal) ||
            b.EndsWith("/translate", StringComparison.Ordinal))
        {
            full = b;
        }
        else if (path.StartsWith("/v1/", StringComparison.Ordinal) && VersionPathSuffixRegex().IsMatch(b))
        {
            full = b + path[3..];
        }
        else
        {
            full = b + path;
        }

        if (!Uri.TryCreate(full, UriKind.Absolute, out var uri) ||
            (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps))
        {
            throw new TranslateException($"无效的接口地址：{full}");
        }
        return uri;
    }
}
