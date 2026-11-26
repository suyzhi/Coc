using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Services.Networking;

namespace Coc.Services.Providers;

/// <summary>
/// Microsoft / Bing 翻译（官方免 Key 网页接口，自动跟随区域域名，国内可直连）。
/// </summary>
public sealed partial class BingTranslator : ITranslationProvider
{
    private const string UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0";

    private sealed record BingSession(string Host, string Ig, string Iid, string Key, string Token, DateTimeOffset ExpiresAt);

    private readonly HttpClient _http;
    private static readonly SemaphoreSlim SessionLock = new(1, 1);
    private static BingSession? _cachedSession;

    [GeneratedRegex(@"IG:""([A-Z0-9]+)""")]
    private static partial Regex IgRegex();

    [GeneratedRegex(@"data-iid=""([^""]+)""")]
    private static partial Regex IidRegex();

    [GeneratedRegex(@"params_AbusePreventionHelper\s*=\s*\[(\d+),""([^""]+)"",(\d+)\]")]
    private static partial Regex AbuseRegex();

    public BingTranslator(HttpClient? http = null)
    {
        _http = http ?? HttpClientHelper.SharedClient;
    }

    public async Task StreamAsync(
        TranslateRequest request,
        ServiceConfig config,
        Action<TranslationEvent> emit,
        CancellationToken ct = default)
    {
        var result = await TranslateAsync(request, _http, ct).ConfigureAwait(false);
        emit(TranslationEvent.Full(result));
    }

    public static async Task<string> TranslateAsync(
        TranslateRequest req,
        HttpClient? http = null,
        CancellationToken ct = default)
    {
        var client = http ?? HttpClientHelper.SharedClient;
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(18));

        var session = await GetSessionAsync(client, forceRefresh: false, cts.Token).ConfigureAwait(false);
        var (ok, text) = await PostTranslateAsync(client, session, req, cts.Token).ConfigureAwait(false);
        if (ok) return text;

        // 令牌失效或限流时自动刷新会话重试一次
        session = await GetSessionAsync(client, forceRefresh: true, cts.Token).ConfigureAwait(false);
        var (ok2, text2) = await PostTranslateAsync(client, session, req, cts.Token).ConfigureAwait(false);
        if (ok2) return text2;

        throw new TranslateException(text2);
    }

    private static async Task<(bool Ok, string ResultOrError)> PostTranslateAsync(
        HttpClient client,
        BingSession session,
        TranslateRequest req,
        CancellationToken ct)
    {
        var fromCode = req.From.BingCode();
        if (string.IsNullOrEmpty(fromCode)) fromCode = "auto-detect";
        var toCode = req.To.BingCode();
        if (string.IsNullOrEmpty(toCode)) toCode = "zh-Hans";

        var url = $"https://{session.Host}/ttranslatev3?isVertical=1&IG={Uri.EscapeDataString(session.Ig)}&IID={Uri.EscapeDataString(session.Iid)}";
        var form = $"fromLang={Uri.EscapeDataString(fromCode)}" +
                   $"&text={Uri.EscapeDataString(req.Text)}" +
                   $"&to={Uri.EscapeDataString(toCode)}" +
                   $"&token={Uri.EscapeDataString(session.Token)}" +
                   $"&key={Uri.EscapeDataString(session.Key)}";

        using var request = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = new StringContent(form, Encoding.UTF8, "application/x-www-form-urlencoded")
        };
        request.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
        request.Headers.TryAddWithoutValidation("Referer", $"https://{session.Host}/translator");

        using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
        await HttpClientHelper.CheckStatusAsync(response, ct).ConfigureAwait(false);

        var body = await response.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
        if (string.IsNullOrWhiteSpace(body)) return (false, "Bing 返回结果为空");

        using var doc = JsonDocument.Parse(body);
        if (doc.RootElement.ValueKind == JsonValueKind.Object &&
            doc.RootElement.TryGetProperty("statusCode", out var codeEl))
        {
            return (false, $"Bing 会话已过期（状态 {codeEl}）");
        }

        if (doc.RootElement.ValueKind != JsonValueKind.Array || doc.RootElement.GetArrayLength() == 0)
            return (false, "Bing 返回格式无法解析");

        var first = doc.RootElement[0];
        if (!first.TryGetProperty("translations", out var translations) ||
            translations.ValueKind != JsonValueKind.Array ||
            translations.GetArrayLength() == 0)
        {
            return (false, "Bing 返回结果为空");
        }

        var translated = translations[0].TryGetProperty("text", out var t) ? t.GetString() : null;
        return translated is not null ? (true, translated) : (false, "Bing 返回结果为空");
    }

    private static async Task<BingSession> GetSessionAsync(HttpClient client, bool forceRefresh, CancellationToken ct)
    {
        if (!forceRefresh && _cachedSession is not null && DateTimeOffset.UtcNow < _cachedSession.ExpiresAt)
            return _cachedSession;

        await SessionLock.WaitAsync(ct).ConfigureAwait(false);
        try
        {
            if (!forceRefresh && _cachedSession is not null && DateTimeOffset.UtcNow < _cachedSession.ExpiresAt)
                return _cachedSession;

            using var req = new HttpRequestMessage(HttpMethod.Get, "https://www.bing.com/translator");
            req.Headers.TryAddWithoutValidation("User-Agent", UserAgent);
            using var resp = await client.SendAsync(req, ct).ConfigureAwait(false);
            await HttpClientHelper.CheckStatusAsync(resp, ct).ConfigureAwait(false);

            var host = resp.RequestMessage?.RequestUri?.Host ?? "www.bing.com";
            var html = await resp.Content.ReadAsStringAsync(ct).ConfigureAwait(false);

            var igMatch = IgRegex().Match(html);
            var abuseMatch = AbuseRegex().Match(html);
            if (!igMatch.Success || !abuseMatch.Success)
                throw new TranslateException("无法初始化 Bing 翻译会话令牌");

            var iidMatch = IidRegex().Match(html);
            var iid = iidMatch.Success ? iidMatch.Groups[1].Value : "translator.5028";
            var ttlMs = long.TryParse(abuseMatch.Groups[3].Value, out var parsed) && parsed > 60_000
                ? Math.Min(parsed - 30_000, 1_800_000)
                : 600_000;

            _cachedSession = new BingSession(
                host,
                igMatch.Groups[1].Value,
                iid,
                abuseMatch.Groups[1].Value,
                abuseMatch.Groups[2].Value,
                DateTimeOffset.UtcNow.AddMilliseconds(ttlMs));
            return _cachedSession;
        }
        finally
        {
            SessionLock.Release();
        }
    }
}
