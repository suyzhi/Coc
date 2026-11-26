using System.Text;
using System.Text.Json.Nodes;
using Coc.Core.Models;
using Coc.Services.Networking;

namespace Coc.Services.Providers;

/// <summary>Anthropic Claude（Messages API，原生 HTTP + SSE）。</summary>
public sealed class ClaudeTranslator : ITranslationProvider
{
    private readonly HttpClient _http;

    public ClaudeTranslator(HttpClient? http = null)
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
        var key = (config.ApiKey ?? "").Trim();
        if (string.IsNullOrEmpty(key))
            throw new TranslateException("请先在设置中填写 Anthropic API Key");

        var uri = HttpClientHelper.ResolveEndpoint(config.BaseUrl, "https://api.anthropic.com", "/v1/messages");
        var model = string.IsNullOrWhiteSpace(config.Model) ? "claude-opus-5" : config.Model.Trim();
        var (system, user) = PromptRenderer.Messages(config, req);

        var body = new JsonObject
        {
            ["model"] = model,
            ["max_tokens"] = config.MaxTokens > 0 ? config.MaxTokens : 4096,
            ["stream"] = true,
            ["messages"] = new JsonArray(new JsonObject { ["role"] = "user", ["content"] = user })
        };
        if (!string.IsNullOrEmpty(system)) body["system"] = system;
        if (config.SendTemperature) body["temperature"] = config.Temperature;

        var official = uri.Host.EndsWith("anthropic.com", StringComparison.OrdinalIgnoreCase);
        if (official && (model.StartsWith("claude-opus-5", StringComparison.Ordinal) ||
                         model.StartsWith("claude-fable", StringComparison.Ordinal) ||
                         model.StartsWith("claude-sonnet-5", StringComparison.Ordinal)))
        {
            body["output_config"] = new JsonObject { ["effort"] = "low" };
        }

        string? betaHeader = null;
        if (official && (model == "claude-opus-5" || model.StartsWith("claude-fable-5-1", StringComparison.Ordinal)))
        {
            betaHeader = "server-side-fallback-2026-07-01";
            body["fallbacks"] = "default";
        }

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
        message.Headers.TryAddWithoutValidation("x-api-key", key);
        message.Headers.TryAddWithoutValidation("anthropic-version", "2023-06-01");
        if (betaHeader is not null)
        {
            message.Headers.TryAddWithoutValidation("anthropic-beta", betaHeader);
        }

        using var response = await http.SendAsync(message, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
        await HttpClientHelper.CheckStatusAsync(response, ct).ConfigureAwait(false);

        await using var stream = await response.Content.ReadAsStreamAsync(ct).ConfigureAwait(false);
        var got = false;
        await SseParser.ReadLinesAsync(stream, payload =>
        {
            var obj = SseParser.ParseJsonObject(payload);
            var type = obj?["type"]?.GetValue<string>();
            if (obj is null || string.IsNullOrEmpty(type)) return true;

            switch (type)
            {
                case "content_block_delta":
                    if (obj["delta"] is JsonObject delta)
                    {
                        var deltaType = delta["type"]?.GetValue<string>();
                        if (deltaType == "text_delta")
                        {
                            var t = delta["text"]?.GetValue<string>();
                            if (t is not null)
                            {
                                got = true;
                                emit(TranslationEvent.Delta(t));
                            }
                        }
                        else if (deltaType == "thinking_delta")
                        {
                            var t = delta["thinking"]?.GetValue<string>();
                            if (!string.IsNullOrEmpty(t))
                            {
                                emit(TranslationEvent.Reasoning(t));
                            }
                        }
                    }
                    break;
                case "message_delta":
                    if (obj["delta"] is JsonObject mDelta && mDelta["stop_reason"]?.GetValue<string>() == "refusal")
                    {
                        throw new TranslateException("模型拒绝了该请求（refusal）");
                    }
                    break;
                case "error":
                    var msg = (obj["error"] as JsonObject)?["message"]?.GetValue<string>() ?? "接口返回错误";
                    throw new TranslateException(msg);
                case "message_stop":
                    return false;
            }
            return true;
        }, ct).ConfigureAwait(false);

        if (!got) throw new TranslateException("模型没有返回内容");
    }
}
