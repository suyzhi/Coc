using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Services.Networking;

namespace Coc.Services.Providers;

/// <summary>DeepL API 翻译服务。</summary>
public sealed class DeepLTranslator : ITranslationProvider
{
    private readonly HttpClient _http;

    public DeepLTranslator(HttpClient? http = null)
    {
        _http = http ?? HttpClientHelper.SharedClient;
    }

    public async Task StreamAsync(
        TranslateRequest request,
        ServiceConfig config,
        Action<TranslationEvent> emit,
        CancellationToken ct = default)
    {
        var result = await TranslateAsync(request, config, _http, ct).ConfigureAwait(false);
        emit(TranslationEvent.Full(result));
    }

    public static async Task<string> TranslateAsync(
        TranslateRequest req,
        ServiceConfig config,
        HttpClient? http = null,
        CancellationToken ct = default)
    {
        var key = (config.ApiKey ?? "").Trim();
        if (string.IsNullOrEmpty(key))
            throw new TranslateException("请先在设置中填写 DeepL API Key");

        var defaultBase = key.EndsWith(":fx", StringComparison.Ordinal)
            ? "https://api-free.deepl.com"
            : "https://api.deepl.com";
        var uri = HttpClientHelper.ResolveEndpoint(config.BaseUrl, defaultBase, "/v2/translate");

        var body = new JsonObject
        {
            ["text"] = new JsonArray(req.Text),
            ["target_lang"] = req.To.DeepLTargetCode()
        };
        var src = req.From.DeepLSourceCode();
        if (!string.IsNullOrEmpty(src)) body["source_lang"] = src;

        using var message = new HttpRequestMessage(HttpMethod.Post, uri)
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json")
        };
        message.Headers.TryAddWithoutValidation("Authorization", $"DeepL-Auth-Key {key}");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(20));

        var client = http ?? HttpClientHelper.SharedClient;
        using var response = await client.SendAsync(message, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
        await HttpClientHelper.CheckStatusAsync(response, cts.Token).ConfigureAwait(false);

        var raw = await response.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
        using var doc = JsonDocument.Parse(raw);
        if (!doc.RootElement.TryGetProperty("translations", out var list) ||
            list.ValueKind != JsonValueKind.Array)
        {
            throw new TranslateException("DeepL 返回格式无法解析");
        }

        var parts = new List<string>();
        foreach (var item in list.EnumerateArray())
        {
            if (item.TryGetProperty("text", out var t) && t.ValueKind == JsonValueKind.String)
            {
                parts.Add(t.GetString() ?? "");
            }
        }
        return string.Join("\n", parts);
    }
}
