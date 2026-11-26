using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using Coc.Core.Models;
using Coc.Services.Networking;

namespace Coc.Services.Providers;

/// <summary>OpenAI 兼容接口（DeepSeek / OpenAI / Kimi / 通义 / OpenRouter / Ollama 等）。</summary>
public sealed class OpenAITranslator : ITranslationProvider
{
    private readonly HttpClient _http;

    public OpenAITranslator(HttpClient? http = null)
    {
        _http = http ?? HttpClientHelper.SharedClient;
    }

    public Task StreamAsync(
        TranslateRequest request,
        ServiceConfig config,
        Action<TranslationEvent> emit,
        CancellationToken ct = default)
        => StreamCoreAsync(request, config, _http, emit, ct);

    public static async Task StreamCoreAsync(
        TranslateRequest req,
        ServiceConfig config,
        HttpClient http,
        Action<TranslationEvent> emit,
        CancellationToken ct = default)
    {
        var uri = HttpClientHelper.ResolveEndpoint(config.BaseUrl, "https://api.openai.com", "/v1/chat/completions");
        var (system, user) = PromptRenderer.Messages(config, req);

        var messages = new JsonArray();
        if (!string.IsNullOrEmpty(system))
        {
            messages.Add(new JsonObject { ["role"] = "system", ["content"] = system });
        }
        messages.Add(new JsonObject { ["role"] = "user", ["content"] = user });

        var body = new JsonObject
        {
            ["model"] = string.IsNullOrWhiteSpace(config.Model) ? "gpt-4o-mini" : config.Model.Trim(),
            ["messages"] = messages,
            ["stream"] = true
        };
        if (config.SendTemperature) body["temperature"] = config.Temperature;
        if (config.MaxTokens > 0) body["max_tokens"] = config.MaxTokens;

        var extra = SseParser.ParseJsonObject(config.ExtraBody);
        if (extra is not null)
        {
            foreach (var kv in extra.ToList())
            {
                body[kv.Key] = kv.Value?.DeepClone();
            }
        }

        using var message = new HttpRequestMessage(HttpMethod.Post, uri)
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json")
        };
        message.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("text/event-stream"));
        var key = (config.ApiKey ?? "").Trim();
        if (!string.IsNullOrEmpty(key))
        {
            message.Headers.Authorization = new AuthenticationHeaderValue("Bearer", key);
        }

        using var response = await http.SendAsync(message, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
        await HttpClientHelper.CheckStatusAsync(response, ct).ConfigureAwait(false);

        await using var stream = await response.Content.ReadAsStreamAsync(ct).ConfigureAwait(false);
        var got = false;
        await SseParser.ReadLinesAsync(stream, payload =>
        {
            var obj = SseParser.ParseJsonObject(payload);
            if (obj is null) return true;

            if (obj["error"] is JsonObject errObj)
            {
                var errMsg = errObj["message"]?.GetValue<string>() ?? "接口返回错误";
                throw new TranslateException(errMsg);
            }

            if (obj["choices"] is not JsonArray choices || choices.Count == 0 || choices[0] is not JsonObject choice)
                return true;

            var delta = (choice["delta"] as JsonObject) ?? (choice["message"] as JsonObject);
            if (delta is null) return true;

            var reasoning = delta["reasoning_content"]?.GetValue<string>()
                ?? delta["reasoning"]?.GetValue<string>();
            if (!string.IsNullOrEmpty(reasoning))
            {
                emit(TranslationEvent.Reasoning(reasoning));
            }

            var content = delta["content"]?.GetValue<string>();
            if (!string.IsNullOrEmpty(content))
            {
                got = true;
                emit(TranslationEvent.Delta(content));
            }
            return true;
        }, ct).ConfigureAwait(false);

        if (!got) throw new TranslateException("模型没有返回内容");
    }
}
