using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Coc.Core;

namespace Coc.Services;

public sealed class TranslateRequest
{
    public string Text { get; set; } = "";
    /// <summary>可能为 Auto</summary>
    public Language From { get; set; } = Language.Auto;
    /// <summary>本地检测到的语言</summary>
    public Language Detected { get; set; } = Language.En;
    public Language To { get; set; } = Language.En;
    public bool IsWord { get; set; }

    public Language EffectiveFrom => From == Language.Auto ? Detected : From;
}

public abstract record TranslationEvent
{
    public sealed record Delta(string Text) : TranslationEvent;
    public sealed record Reasoning(string Text) : TranslationEvent;
    public sealed record Full(string Text) : TranslationEvent;
}

public sealed class TranslateException : Exception
{
    public TranslateException(string message) : base(message) { }
}

public static class Http
{
    public static readonly HttpClient Client = Create();

    private static HttpClient Create()
    {
        var handler = new SocketsHttpHandler
        {
            PooledConnectionLifetime = TimeSpan.FromMinutes(10),
            ConnectTimeout = TimeSpan.FromSeconds(20),
        };
        var c = new HttpClient(handler) { Timeout = TimeSpan.FromMinutes(5) };
        c.DefaultRequestHeaders.UserAgent.ParseAdd("Coc/1.1 (Windows)");
        return c;
    }

    public static async Task CheckStatusAsync(HttpResponseMessage resp, Func<Task<string>> body)
    {
        if ((int)resp.StatusCode is >= 200 and < 300) return;
        var text = await body();
        throw new TranslateException($"HTTP {(int)resp.StatusCode}：{ExtractErrorMessage(text)}");
    }

    public static string ExtractErrorMessage(string text)
    {
        try
        {
            var node = JsonNode.Parse(text);
            if (node is JsonObject obj)
            {
                if (obj["error"] is JsonObject err && err["message"] is JsonValue m1) return m1.ToString();
                if (obj["message"] is JsonValue m2) return m2.ToString();
                if (obj["error"] is JsonValue e1) return e1.ToString();
            }
        }
        catch { /* 非 JSON，按原文截断 */ }
        return text.Length > 300 ? text[..300] : text;
    }

    /// <summary>拼接 baseURL 与路径；若用户已填写完整路径则直接使用。</summary>
    public static string Endpoint(string baseUrl, string defaultBase, string path)
    {
        var b = (baseUrl ?? "").Trim();
        if (b.Length == 0) b = defaultBase;
        while (b.EndsWith('/')) b = b[..^1];
        string full;
        if (b.EndsWith(path, StringComparison.Ordinal)
            || b.EndsWith("/completions", StringComparison.Ordinal)
            || b.EndsWith("/messages", StringComparison.Ordinal)
            || b.EndsWith("/translate", StringComparison.Ordinal))
        {
            full = b;
        }
        else if (path.StartsWith("/v1/", StringComparison.Ordinal) && System.Text.RegularExpressions.Regex.IsMatch(b, @"/v\d+(beta)?$"))
        {
            // 形如 .../v1、.../api/paas/v4、.../v1beta 的地址只追加后半段路径
            full = b + path[3..];
        }
        else
        {
            full = b + path;
        }
        if (!Uri.TryCreate(full, UriKind.Absolute, out var uri) || (uri.Scheme != "http" && uri.Scheme != "https"))
            throw new TranslateException("无效的接口地址：" + full);
        return full;
    }
}

// MARK: - SSE 解析

public static class Sse
{
    /// <summary>逐行读取 SSE，按到达顺序产出每个 data 负载（真正的流式输出）。</summary>
    public static async IAsyncEnumerable<string> ReadDataAsync(
        Stream stream,
        [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct = default)
    {
        using var reader = new StreamReader(stream, Encoding.UTF8);
        while (true)
        {
            ct.ThrowIfCancellationRequested();
            var line = await reader.ReadLineAsync(ct).ConfigureAwait(false);
            if (line is null) yield break;
            if (!line.StartsWith("data:", StringComparison.Ordinal)) continue;
            var payload = line[5..].Trim();
            if (payload == "[DONE]") break;
            yield return payload;
        }
    }

    public static JsonNode? Json(string s)
    {
        try { return JsonNode.Parse(s); } catch { return null; }
    }
}

// MARK: - 提示词渲染

public static class PromptRenderer
{
    public static string Render(string template, TranslateRequest req)
    {
        var from = req.EffectiveFrom;
        var outText = template
            .Replace("{from}", from.PromptName())
            .Replace("{to}", req.To.PromptName())
            .Replace("{from_zh}", from.DisplayName())
            .Replace("{to_zh}", req.To.DisplayName());
        if (outText.Contains("{text}")) outText = outText.Replace("{text}", req.Text);
        else outText += "\n\n" + req.Text;
        return outText;
    }

    public static (string System, string User) Messages(ServiceConfig config, TranslateRequest req)
    {
        string template;
        if (req.IsWord && !string.IsNullOrWhiteSpace(config.WordPrompt)) template = config.WordPrompt;
        else if (!string.IsNullOrWhiteSpace(config.UserPrompt)) template = config.UserPrompt;
        else template = PromptPreset.Translate.User;

        var system = config.SystemPrompt
            .Replace("{from}", req.EffectiveFrom.PromptName())
            .Replace("{to}", req.To.PromptName());
        return (system, Render(template, req));
    }
}

// MARK: - 翻译服务总入口

public static class TranslatorHub
{
    public static async IAsyncEnumerable<TranslationEvent> Stream(
        ServiceConfig config, TranslateRequest req,
        [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct = default)
    {
        switch (config.Type)
        {
            case ServiceType.Google:
                yield return new TranslationEvent.Full(await GoogleTranslator.TranslateAsync(req, ct));
                break;
            case ServiceType.Microsoft:
                yield return new TranslationEvent.Full(await MicrosoftTranslator.TranslateAsync(req, config, ct));
                break;
            case ServiceType.DeepL:
                yield return new TranslationEvent.Full(await DeepLTranslator.TranslateAsync(req, config, ct));
                break;
            case ServiceType.OpenAi:
                await foreach (var ev in OpenAiTranslator.StreamAsync(req, config, ct)) yield return ev;
                break;
            case ServiceType.Claude:
                await foreach (var ev in ClaudeTranslator.StreamAsync(req, config, ct)) yield return ev;
                break;
        }
    }

    /// <summary>非流式：收集完整结果（静默替换等场景使用）。</summary>
    public static async Task<string> TranslateAsync(ServiceConfig config, TranslateRequest req, CancellationToken ct = default)
    {
        var sb = new StringBuilder();
        await foreach (var ev in Stream(config, req, ct))
        {
            if (ev is TranslationEvent.Delta d) sb.Append(d.Text);
            else if (ev is TranslationEvent.Full f) { sb.Clear(); sb.Append(f.Text); }
        }
        return sb.ToString().Trim();
    }
}

// MARK: - Google（免 Key 网页接口）

public static class GoogleTranslator
{
    /// <summary>
    /// 免 Key 的网页接口。Google 对 `client=gtx` 限流很凶（常年返回 429），
    /// 所以按可用性依次尝试多个 client / 域名。
    /// </summary>
    private static readonly (string Host, string Client)[] Variants =
    [
        ("https://translate.googleapis.com", "dict-chrome-ex"),
        ("https://clients5.google.com", "dict-chrome-ex"),
        ("https://translate.googleapis.com", "gtx"),
    ];

    public static async Task<string> TranslateAsync(TranslateRequest req, CancellationToken ct)
    {
        TranslateException? last = null;
        foreach (var (host, client) in Variants)
        {
            try
            {
                return await OnceAsync(host, client, req, ct).ConfigureAwait(false);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested) { throw; }
            catch (TranslateException ex)
            {
                last = ex;
                Log.Warn($"Google 翻译 {client}@{host} 失败：{ex.Message}");
            }
            catch (Exception ex)
            {
                last = new TranslateException(ex.Message);
                Log.Warn($"Google 翻译 {client}@{host} 出错：{ex.Message}");
            }
        }
        throw last ?? new TranslateException("Google 翻译不可用");
    }

    private static async Task<string> OnceAsync(string host, string client, TranslateRequest req, CancellationToken ct)
    {
        var url = host + "/translate_a/single"
                  + "?client=" + client
                  + "&sl=" + Uri.EscapeDataString(req.From.GoogleCode())
                  + "&tl=" + Uri.EscapeDataString(req.To.GoogleCode())
                  + "&dt=t&dj=1";

        using var request = new HttpRequestMessage(HttpMethod.Post, url);
        request.Content = new StringContent("q=" + Uri.EscapeDataString(req.Text), Encoding.UTF8,
            "application/x-www-form-urlencoded");
        request.Headers.TryAddWithoutValidation("User-Agent",
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(15));
        using var resp = await Http.Client.SendAsync(request, cts.Token).ConfigureAwait(false);
        var body = await resp.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
        if ((int)resp.StatusCode is < 200 or >= 300)
            throw new TranslateException($"HTTP {(int)resp.StatusCode}：{Http.ExtractErrorMessage(body)}");

        var node = Sse.Json(body);
        if (node is null) throw new TranslateException("Google 返回格式无法解析");

        // dj=1 时是对象；个别 client 会回退成老式嵌套数组
        if (node["sentences"] is JsonArray sentences)
        {
            var sb = new StringBuilder();
            foreach (var s in sentences) if (s?["trans"] is JsonValue v) sb.Append(v.ToString());
            if (sb.Length > 0) return sb.ToString();
            throw new TranslateException("Google 没有返回译文");
        }

        if (node is JsonArray outer && outer.Count > 0 && outer[0] is JsonArray groups)
        {
            var sb = new StringBuilder();
            foreach (var g in groups)
                if (g is JsonArray pair && pair.Count > 0 && pair[0] is JsonValue v)
                    sb.Append(v.ToString());
            if (sb.Length > 0) return sb.ToString();
        }

        throw new TranslateException("Google 返回格式无法解析");
    }
}

// MARK: - Microsoft 翻译（Azure Translator，替代 macOS 的离线 Apple 翻译）

public static class MicrosoftTranslator
{
    public static async Task<string> TranslateAsync(TranslateRequest req, ServiceConfig config, CancellationToken ct)
    {
        var key = config.ApiKey.Trim();
        if (key.Length == 0) throw new TranslateException("请先在设置中填写 Microsoft 翻译的 API Key");
        var url = Http.Endpoint(config.BaseUrl, "https://api.cognitive.microsofttranslator.com", "/translate")
                  + "?api-version=3.0&to=" + Uri.EscapeDataString(req.To.MsCode());
        if (req.From != Language.Auto) url += "&from=" + Uri.EscapeDataString(req.From.MsCode());

        using var request = new HttpRequestMessage(HttpMethod.Post, url);
        request.Headers.TryAddWithoutValidation("Ocp-Apim-Subscription-Key", key);
        if (!string.IsNullOrWhiteSpace(config.Region))
            request.Headers.TryAddWithoutValidation("Ocp-Apim-Subscription-Region", config.Region.Trim());
        var payload = new JsonArray { new JsonObject { ["Text"] = req.Text } };
        request.Content = new StringContent(payload.ToJsonString(), Encoding.UTF8, "application/json");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(20));
        using var resp = await Http.Client.SendAsync(request, cts.Token).ConfigureAwait(false);
        var body = await resp.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
        await Http.CheckStatusAsync(resp, () => Task.FromResult(body)).ConfigureAwait(false);
        var node = Sse.Json(body);
        if (node is not JsonArray arr || arr.Count == 0 || arr[0]?["translations"] is not JsonArray trs)
            throw new TranslateException("Microsoft 翻译返回格式无法解析");
        var sb = new StringBuilder();
        foreach (var t in trs) if (t?["text"] is JsonValue v) sb.Append(v.ToString());
        return sb.ToString();
    }
}

// MARK: - DeepL

public static class DeepLTranslator
{
    public static async Task<string> TranslateAsync(TranslateRequest req, ServiceConfig config, CancellationToken ct)
    {
        var key = config.ApiKey.Trim();
        if (key.Length == 0) throw new TranslateException("请先在设置中填写 DeepL API Key");
        var defaultBase = key.EndsWith(":fx", StringComparison.Ordinal) ? "https://api-free.deepl.com" : "https://api.deepl.com";
        var url = Http.Endpoint(config.BaseUrl, defaultBase, "/v2/translate");

        using var request = new HttpRequestMessage(HttpMethod.Post, url);
        request.Headers.TryAddWithoutValidation("Authorization", "DeepL-Auth-Key " + key);
        var body = new JsonObject
        {
            ["text"] = new JsonArray { req.Text },
            ["target_lang"] = req.To.DeepLTargetCode(),
        };
        var src = req.From.DeepLSourceCode();
        if (src is not null) body["source_lang"] = src;
        request.Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromSeconds(25));
        using var resp = await Http.Client.SendAsync(request, cts.Token).ConfigureAwait(false);
        var text = await resp.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
        await Http.CheckStatusAsync(resp, () => Task.FromResult(text)).ConfigureAwait(false);
        var node = Sse.Json(text);
        if (node?["translations"] is not JsonArray list) throw new TranslateException("DeepL 返回格式无法解析");
        var sb = new StringBuilder();
        foreach (var t in list) if (t?["text"] is JsonValue v) sb.Append(v.ToString()).Append('\n');
        return sb.ToString().TrimEnd('\n');
    }
}

// MARK: - OpenAI 兼容（DeepSeek / OpenAI / Kimi / 通义 / OpenRouter / Ollama ...）

public static class OpenAiTranslator
{
    public static async IAsyncEnumerable<TranslationEvent> StreamAsync(
        TranslateRequest req, ServiceConfig config,
        [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct = default)
    {
        var url = Http.Endpoint(config.BaseUrl, "https://api.openai.com", "/v1/chat/completions");
        using var request = new HttpRequestMessage(HttpMethod.Post, url);
        request.Headers.TryAddWithoutValidation("Accept", "text/event-stream");
        var key = config.ApiKey.Trim();
        if (key.Length > 0) request.Headers.TryAddWithoutValidation("Authorization", "Bearer " + key);

        var (system, user) = PromptRenderer.Messages(config, req);
        var messages = new JsonArray();
        if (!string.IsNullOrEmpty(system)) messages.Add(new JsonObject { ["role"] = "system", ["content"] = system });
        messages.Add(new JsonObject { ["role"] = "user", ["content"] = user });

        var body = new JsonObject
        {
            ["model"] = string.IsNullOrWhiteSpace(config.Model) ? "gpt-4o-mini" : config.Model,
            ["messages"] = messages,
            ["stream"] = true,
        };
        if (config.SendTemperature) body["temperature"] = config.Temperature;
        if (config.MaxTokens > 0) body["max_tokens"] = config.MaxTokens;
        MergeExtraBody(body, config.ExtraBody);
        request.Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromMinutes(4));
        using var resp = await Http.Client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
        if ((int)resp.StatusCode is < 200 or >= 300)
        {
            var err = await resp.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
            throw new TranslateException($"HTTP {(int)resp.StatusCode}：{Http.ExtractErrorMessage(err)}");
        }

        await using var stream = await resp.Content.ReadAsStreamAsync(cts.Token).ConfigureAwait(false);
        var got = false;

        await foreach (var payload in Sse.ReadDataAsync(stream, cts.Token).ConfigureAwait(false))
        {
            var obj = Sse.Json(payload);
            if (obj is null) continue;
            if (obj["error"] is JsonObject errObj)
                throw new TranslateException(errObj["message"]?.ToString() ?? "接口返回错误");
            if (obj["choices"] is not JsonArray choices || choices.Count == 0) continue;
            var choice = choices[0];
            var delta = choice?["delta"] as JsonObject ?? choice?["message"] as JsonObject ?? new JsonObject();
            var reasoning = delta["reasoning_content"]?.ToString() ?? delta["reasoning"]?.ToString();
            if (!string.IsNullOrEmpty(reasoning)) yield return new TranslationEvent.Reasoning(reasoning);
            var content = delta["content"]?.ToString();
            if (!string.IsNullOrEmpty(content))
            {
                got = true;
                yield return new TranslationEvent.Delta(content);
            }
        }
        if (!got) throw new TranslateException("模型没有返回内容");
    }

    internal static void MergeExtraBody(JsonObject body, string extraBody)
    {
        if (string.IsNullOrWhiteSpace(extraBody)) return;
        try
        {
            if (Sse.Json(extraBody) is JsonObject extra)
                foreach (var kv in extra.ToList())
                {
                    extra.Remove(kv.Key);
                    body[kv.Key] = kv.Value?.DeepClone();
                }
        }
        catch { /* 附加字段写错时忽略 */ }
    }
}

// MARK: - Anthropic Claude（Messages API，原生 HTTP + SSE）

public static class ClaudeTranslator
{
    public static async IAsyncEnumerable<TranslationEvent> StreamAsync(
        TranslateRequest req, ServiceConfig config,
        [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct = default)
    {
        var key = config.ApiKey.Trim();
        if (key.Length == 0) throw new TranslateException("请先在设置中填写 Anthropic API Key");
        var url = Http.Endpoint(config.BaseUrl, "https://api.anthropic.com", "/v1/messages");
        var model = string.IsNullOrWhiteSpace(config.Model) ? "claude-opus-5" : config.Model;

        using var request = new HttpRequestMessage(HttpMethod.Post, url);
        request.Headers.TryAddWithoutValidation("x-api-key", key);
        request.Headers.TryAddWithoutValidation("anthropic-version", "2023-06-01");

        var (system, user) = PromptRenderer.Messages(config, req);
        var body = new JsonObject
        {
            ["model"] = model,
            ["max_tokens"] = config.MaxTokens > 0 ? config.MaxTokens : 4096,
            ["stream"] = true,
            ["messages"] = new JsonArray { new JsonObject { ["role"] = "user", ["content"] = user } },
        };
        if (!string.IsNullOrEmpty(system)) body["system"] = system;
        // 新一代模型不再接受 temperature；仅在用户显式开启时发送
        if (config.SendTemperature) body["temperature"] = config.Temperature;

        // 翻译属于低延迟场景：官方接口上的 Opus 5 / Fable 系列使用 low effort，并开启服务端拒答回退
        var official = new Uri(url).Host.EndsWith("anthropic.com", StringComparison.Ordinal);
        if (official && (model.StartsWith("claude-opus-5", StringComparison.Ordinal)
                         || model.StartsWith("claude-fable", StringComparison.Ordinal)
                         || model.StartsWith("claude-sonnet-5", StringComparison.Ordinal)))
            body["output_config"] = new JsonObject { ["effort"] = "low" };
        if (official && (model == "claude-opus-5" || model.StartsWith("claude-fable-5-1", StringComparison.Ordinal)))
        {
            request.Headers.TryAddWithoutValidation("anthropic-beta", "server-side-fallback-2026-07-01");
            body["fallbacks"] = "default";
        }
        OpenAiTranslator.MergeExtraBody(body, config.ExtraBody);
        request.Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json");

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(TimeSpan.FromMinutes(4));
        using var resp = await Http.Client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
        if ((int)resp.StatusCode is < 200 or >= 300)
        {
            var err = await resp.Content.ReadAsStringAsync(cts.Token).ConfigureAwait(false);
            throw new TranslateException($"HTTP {(int)resp.StatusCode}：{Http.ExtractErrorMessage(err)}");
        }

        await using var stream = await resp.Content.ReadAsStreamAsync(cts.Token).ConfigureAwait(false);
        var got = false;
        var stop = false;

        await foreach (var payload in Sse.ReadDataAsync(stream, cts.Token).ConfigureAwait(false))
        {
            var obj = Sse.Json(payload);
            if (obj?["type"] is not JsonValue typeValue) continue;
            switch (typeValue.ToString())
            {
                case "content_block_delta":
                    if (obj["delta"] is JsonObject delta)
                    {
                        if (delta["type"]?.ToString() == "text_delta" && delta["text"]?.ToString() is { Length: > 0 } t)
                        {
                            got = true;
                            yield return new TranslationEvent.Delta(t);
                        }
                        else if (delta["type"]?.ToString() == "thinking_delta" && delta["thinking"]?.ToString() is { Length: > 0 } th)
                        {
                            yield return new TranslationEvent.Reasoning(th);
                        }
                    }
                    break;
                case "message_delta":
                    if (obj["delta"] is JsonObject md && md["stop_reason"]?.ToString() == "refusal")
                        throw new TranslateException("模型拒绝了该请求（refusal）");
                    break;
                case "error":
                    throw new TranslateException((obj["error"] as JsonObject)?["message"]?.ToString() ?? "接口返回错误");
                case "message_stop":
                    stop = true;
                    break;
            }
            if (stop) break;
        }
        if (!got) throw new TranslateException("模型没有返回内容");
    }
}
