using System.Net;
using System.Net.Http;
using System.Text;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Services;
using Coc.Services.Networking;
using Xunit;

namespace Coc.Tests;

public sealed class ServicesTests
{
    private sealed class StubHttpMessageHandler(Func<HttpRequestMessage, HttpResponseMessage> handler) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
            => Task.FromResult(handler(request));
    }

    private sealed class MockProvider(params TranslationEvent[] events) : ITranslationProvider
    {
        public Task StreamAsync(TranslateRequest request, ServiceConfig config, Action<TranslationEvent> emit, CancellationToken ct = default)
        {
            foreach (var ev in events) emit(ev);
            return Task.CompletedTask;
        }
    }

    [Fact]
    public void EndpointJoining()
    {
        static string Ep(string b, string p) => HttpClientHelper.ResolveEndpoint(b, "https://x.com", p).AbsoluteUri;
        Assert.Equal("https://api.deepseek.com/v1/chat/completions", Ep("https://api.deepseek.com", "/v1/chat/completions"));
        Assert.Equal("https://api.openai.com/v1/chat/completions", Ep("https://api.openai.com/v1/", "/v1/chat/completions"));
        Assert.Equal("https://open.bigmodel.cn/api/paas/v4/chat/completions", Ep("https://open.bigmodel.cn/api/paas/v4", "/v1/chat/completions"));
        Assert.Equal("http://localhost:11434/v1/chat/completions", Ep("http://localhost:11434/v1/chat/completions", "/v1/chat/completions"));
        Assert.Equal("https://api.anthropic.com/v1/messages", Ep("https://api.anthropic.com", "/v1/messages"));
        Assert.Equal("https://x.com/v1/messages", Ep("", "/v1/messages"));
    }

    [Fact]
    public void ErrorExtraction()
    {
        Assert.Equal("invalid api key", HttpClientHelper.ExtractErrorMessage("""{"error":{"message":"invalid api key"}}"""));
        Assert.Equal("rate limited", HttpClientHelper.ExtractErrorMessage("""{"message":"rate limited"}"""));
        Assert.Equal("bad request", HttpClientHelper.ExtractErrorMessage("""{"error":"bad request"}"""));
        Assert.Equal("plain error", HttpClientHelper.ExtractErrorMessage("plain error"));
    }

    [Fact]
    public void PromptRendering()
    {
        var cfg = new ServiceConfig(ServiceType.OpenAI, "t")
        {
            SystemPrompt = "From {from} ({from_zh}) to {to} ({to_zh})",
            UserPrompt = "Translate from {from} to {to}: {text}",
            WordPrompt = "Explain {text} in {to_zh}"
        };

        var wordReq = new TranslateRequest("apple", Language.Auto, Language.En, Language.ZhHans, IsWord: true);
        var (sys, user) = PromptRenderer.Messages(cfg, wordReq);
        Assert.Equal("From English (英语) to Simplified Chinese (简体中文)", sys);
        Assert.Equal("Explain apple in 简体中文", user);

        var sentReq = wordReq with { IsWord = false };
        Assert.Equal("Translate from English to Simplified Chinese: apple", PromptRenderer.Messages(cfg, sentReq).User);
        Assert.Equal("请翻译为简体中文：\n\napple", PromptRenderer.Render("请翻译为{to_zh}：", sentReq));
    }

    [Fact]
    public async Task SseAndValidation()
    {
        var parsed = SseParser.ParseJsonObject("""{"type":"message_stop"}""");
        Assert.Equal("message_stop", parsed?["type"]?.GetValue<string>());
        Assert.Null(SseParser.ParseJsonObject("not-json"));

        var req = new TranslateRequest("hello", Language.En, Language.En, Language.ZhHans, IsWord: true);
        await Assert.ThrowsAsync<TranslateException>(() =>
            TranslatorHub.TranslateAsync(ServiceConfig.MakeDefault(ServiceType.DeepL), req));
        await Assert.ThrowsAsync<TranslateException>(() =>
            TranslatorHub.TranslateAsync(ServiceConfig.MakeDefault(ServiceType.Claude), req));
    }

    [Fact]
    public async Task InjectableTranslationClientAndProvider()
    {
        var client = new DefaultTranslationClient(new Dictionary<ServiceType, ITranslationProvider>
        {
            [ServiceType.OpenAI] = new MockProvider(
                TranslationEvent.Reasoning("先分析语境"),
                TranslationEvent.Delta("  你好，"),
                TranslationEvent.Delta("世界  "))
        });

        var cfg = ServiceConfig.MakeDefault(ServiceType.OpenAI);
        var req = new TranslateRequest("Hello world", Language.En, Language.En, Language.ZhHans, IsWord: false);
        var output = await client.TranslateAsync(cfg, req);
        Assert.Equal("你好，世界", output);
    }

    [Fact]
    public async Task OpenAIAndClaudeStreaming()
    {
        var handler = new StubHttpMessageHandler(request =>
        {
            var url = request.RequestUri!.AbsoluteUri;
            if (url.Contains("mock-openai.local", StringComparison.Ordinal))
            {
                const string sse =
                    "data: {\"choices\":[{\"delta\":{\"reasoning_content\":\"思考\"}}]}\n\n" +
                    "data: {\"choices\":[{\"delta\":{\"content\":\"你好,\"}}]}\n\n" +
                    "data: {\"choices\":[{\"delta\":{\"content\":\"世界\"}}]}\n\n" +
                    "data: [DONE]\n";
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(sse, Encoding.UTF8, "text/event-stream") };
            }
            if (url.Contains("mock-claude.local", StringComparison.Ordinal))
            {
                const string sse =
                    "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"分析\"}}\n\n" +
                    "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Claude说你好\"}}\n\n" +
                    "data: {\"type\":\"message_stop\"}\n";
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(sse, Encoding.UTF8, "text/event-stream") };
            }
            return new HttpResponseMessage(HttpStatusCode.NotFound);
        });

        using var http = new HttpClient(handler);
        var client = new DefaultTranslationClient(DefaultTranslationClient.BuildBuiltInProviders(http));
        var req = new TranslateRequest("Hello", Language.En, Language.En, Language.ZhHans, IsWord: true);

        var openAiCfg = ServiceConfig.MakeDefault(ServiceType.OpenAI);
        openAiCfg.BaseUrl = "https://mock-openai.local/v1";
        var reasoning = "";
        var text = "";
        await foreach (var ev in client.StreamAsync(openAiCfg, req))
        {
            if (ev.Kind == TranslationEventKind.Reasoning) reasoning += ev.Text;
            else if (ev.Kind == TranslationEventKind.Delta) text += ev.Text;
            else if (ev.Kind == TranslationEventKind.Full) text = ev.Text;
        }
        Assert.Equal("思考", reasoning);
        Assert.Equal("你好,世界", text);

        var claudeCfg = ServiceConfig.MakeDefault(ServiceType.Claude);
        claudeCfg.BaseUrl = "https://mock-claude.local";
        claudeCfg.ApiKey = "test-key";
        var claudeOut = await client.TranslateAsync(claudeCfg, req);
        Assert.Equal("Claude说你好", claudeOut);
    }
}
