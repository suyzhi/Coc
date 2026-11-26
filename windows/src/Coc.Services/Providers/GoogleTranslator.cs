using System.Text;
using System.Text.Json;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Services.Networking;

namespace Coc.Services.Providers;

/// <summary>Google 翻译（免 Key 网页接口）。</summary>
public sealed class GoogleTranslator : ITranslationProvider
{
    private readonly HttpClient _http;

    public GoogleTranslator(HttpClient? http = null)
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
        var sl = Uri.EscapeDataString(req.From.GoogleCode());
        var tl = Uri.EscapeDataString(req.To.GoogleCode());
        var escapedQ = Uri.EscapeDataString(req.Text);
        var baseUrl = $"https://translate.googleapis.com/translate_a/single?client=gtx&sl={sl}&tl={tl}&dt=t&dj=1";

        HttpRequestMessage message;
        if (escapedQ.Length <= 1800)
        {
            message = new HttpRequestMessage(HttpMethod.Get, $"{baseUrl}&q={escapedQ}");
        }
        else
        {
            message = new HttpRequestMessage(HttpMethod.Post, baseUrl)
            {
                Content = new StringContent("q=" + escapedQ, Encoding.UTF8, "application/x-www-form-urlencoded")
            };
        }
        using var _ = message;
        message.Headers.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(15));

        using var response = await client.SendAsync(message, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
        await HttpClientHelper.CheckStatusAsync(response, cts.Token).ConfigureAwait(false);

        var body = await response.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
        using var doc = JsonDocument.Parse(body);
        if (!doc.RootElement.TryGetProperty("sentences", out var sentences) ||
            sentences.ValueKind != JsonValueKind.Array)
        {
            throw new TranslateException("Google 返回格式无法解析");
        }

        var sb = new StringBuilder();
        foreach (var item in sentences.EnumerateArray())
        {
            if (item.TryGetProperty("trans", out var trans) && trans.ValueKind == JsonValueKind.String)
            {
                sb.Append(trans.GetString());
            }
        }
        return sb.ToString();
    }
}
