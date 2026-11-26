using System.Diagnostics;
using System.Runtime.InteropServices;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Text;
using Coc.Services;
using Coc.Services.Networking;
using Coc.Platform.Capture;

namespace Coc.App.AppShell;

/// <summary>
/// `Coc.exe --selftest`：无界面命令行自检，验证文本处理、语言检测、接口地址拼接、OCR 行合并、Windows OCR 语言包与翻译服务连通性。
/// </summary>
public static class SelfTest
{
    [DllImport("kernel32.dll")]
    private static extern bool AttachConsole(int dwProcessId);

    private const int ATTACH_PARENT_PROCESS = -1;

    public static async Task<int> RunAsync()
    {
        if (!Console.IsOutputRedirected)
        {
            try { AttachConsole(ATTACH_PARENT_PROCESS); } catch { }
            try { Console.OutputEncoding = global::System.Text.Encoding.UTF8; } catch { }
        }

        var failed = 0;
        void Check(string name, string got, string want)
        {
            var ok = got == want;
            if (!ok) failed++;
            Console.WriteLine($"{(ok ? "✓" : "✗")} {name}: {got}{(ok ? "" : $"  (期望 {want})")}");
        }

        Check("拆分驼峰", TextProcessor.SplitIdentifier("getUserName"), "get user name");
        Check("拆分下划线", TextProcessor.SplitIdentifier("max_retry_count"), "max retry count");
        Check("普通句子不拆", TextProcessor.SplitIdentifier("hello world"), "hello world");
        Check("合并换行", TextProcessor.MergeLines("This is a long\nsentence that wraps.\n\nNew para-\ngraph here."),
            "This is a long sentence that wraps.\n\nNew paragraph here.");
        Check("合并中文换行", TextProcessor.MergeLines("这是第一行\n第二行"), "这是第一行第二行");
        Check("检测英文", LanguageDetector.Detect("The quick brown fox").ToRawValue(), "en");
        Check("检测中文", LanguageDetector.Detect("今天天气不错").ToRawValue(), "zh-Hans");
        Check("检测日文", LanguageDetector.Detect("こんにちは、世界").ToRawValue(), "ja");
        Check("检测韩文", LanguageDetector.Detect("안녕하세요").ToRawValue(), "ko");
        Check("单词判定", TextProcessor.IsWordLike("serendipity").ToString().ToLowerInvariant(), "true");
        Check("句子判定", TextProcessor.IsWordLike("I like apples very much.").ToString().ToLowerInvariant(), "false");

        static string Ep(string baseUrl, string path) => HttpClientHelper.ResolveEndpoint(baseUrl, "https://x.com", path).AbsoluteUri;
        Check("地址 deepseek", Ep("https://api.deepseek.com", "/v1/chat/completions"), "https://api.deepseek.com/v1/chat/completions");
        Check("地址 /v1", Ep("https://api.openai.com/v1/", "/v1/chat/completions"), "https://api.openai.com/v1/chat/completions");
        Check("地址 智谱 v4", Ep("https://open.bigmodel.cn/api/paas/v4", "/v1/chat/completions"), "https://open.bigmodel.cn/api/paas/v4/chat/completions");
        Check("地址 完整", Ep("http://localhost:11434/v1/chat/completions", "/v1/chat/completions"), "http://localhost:11434/v1/chat/completions");
        Check("地址 claude", Ep("https://api.anthropic.com", "/v1/messages"), "https://api.anthropic.com/v1/messages");

        var cfg = new ServiceConfig(ServiceType.OpenAI, "t")
        {
            UserPrompt = "Translate from {from} to {to}: {text}",
            WordPrompt = "Explain {text} in {to_zh}"
        };
        var req = new TranslateRequest("apple", Language.Auto, Language.En, Language.ZhHans, IsWord: true);
        Check("提示词-单词", PromptRenderer.Messages(cfg, req).User, "Explain apple in 简体中文");
        Check("提示词-句子", PromptRenderer.Messages(cfg, req with { IsWord = false }).User, "Translate from English to Simplified Chinese: apple");

        var svc = ServiceConfig.MakeDefault(ServiceType.OpenAI);
        svc.Name = "DeepSeek · 解释 · 解释 · 解释";
        svc.ApplyPurpose(PromptPreset.Explain);
        Check("切换用途-名称", svc.Name, "DeepSeek · 解释");
        Check("切换用途-提示词", $"{svc.UserPrompt == PromptPreset.Explain.User} {svc.ManualTrigger}".ToLowerInvariant(), "true true");
        Check("匹配用途", PromptPreset.Match(svc)?.Id ?? "null", "explain");
        svc.ApplyPurpose(PromptPreset.Translate);
        Check("切回翻译", $"{svc.Name} {PromptPreset.Match(svc)?.Id ?? "null"} {svc.ManualTrigger.ToString().ToLowerInvariant()}", "DeepSeek translate false");
        svc.ApplyPurpose(PromptPreset.Polish);
        svc.ApplyProvider(ProviderPreset.AI.First(p => p.Id == "kimi"));
        Check("切换服务商", $"{svc.Name} | {svc.BaseUrl}", "Kimi · 润色 | https://api.moonshot.cn/v1");

        var ocrLangs = OcrService.AvailableLanguages();
        Console.WriteLine($"✓ Windows OCR 已安装语言 ({ocrLangs.Count}): {string.Join(", ", ocrLangs.Select(l => l.Tag))}");

        var gReq = new TranslateRequest("Hello, world! How are you?", Language.Auto, Language.En, Language.ZhHans, IsWord: false);
        var sw = Stopwatch.StartNew();
        try
        {
            var bingOut = await TranslatorHub.TranslateAsync(ServiceConfig.MakeDefault(ServiceType.Bing), gReq);
            Console.WriteLine($"✓ Bing 翻译 ({sw.Elapsed.TotalSeconds:0.00}s): {bingOut}");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"! Bing 翻译失败（网络问题不影响其它功能）: {ex.Message}");
        }

        sw.Restart();
        try
        {
            var googleOut = await TranslatorHub.TranslateAsync(ServiceConfig.MakeDefault(ServiceType.Google), gReq);
            Console.WriteLine($"✓ Google 翻译 ({sw.Elapsed.TotalSeconds:0.00}s): {googleOut}");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"! Google 翻译失败（网络问题不影响其它功能）: {ex.Message}");
        }

        var mockBase = Environment.GetEnvironmentVariable("COC_MOCK_BASE");
        if (!string.IsNullOrEmpty(mockBase))
        {
            var o = ServiceConfig.MakeDefault(ServiceType.OpenAI);
            o.BaseUrl = mockBase + "/v1";
            var c = ServiceConfig.MakeDefault(ServiceType.Claude);
            c.BaseUrl = mockBase;
            c.ApiKey = "k";

            var reasoning = "";
            var text = "";
            try
            {
                await foreach (var ev in TranslatorHub.StreamAsync(o, gReq))
                {
                    if (ev.Kind == TranslationEventKind.Reasoning) reasoning += ev.Text;
                    if (ev.Kind == TranslationEventKind.Delta) text += ev.Text;
                }
            }
            catch (Exception ex) { text = "ERR " + ex.Message; }
            Check("OpenAI 流式", text + "|" + reasoning, "你好,世界|思考");

            string claudeOut;
            try { claudeOut = await TranslatorHub.TranslateAsync(c, gReq); }
            catch (Exception ex) { claudeOut = "ERR " + ex.Message; }
            Check("Claude 流式", claudeOut, "Claude说你好");
        }

        Console.WriteLine(failed == 0 ? "全部通过" : $"{failed} 项失败");
        return failed == 0 ? 0 : 1;
    }
}
