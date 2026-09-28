using System.Diagnostics;
using System.Text;
using Coc.Core;
using Coc.Platform;
using Coc.Services;

namespace Coc;

/// <summary>
/// `Coc.exe --selftest`：不启动界面，检查文本处理、语言检测、接口地址拼接、提示词渲染与各服务连通性。
/// 对应 macOS 版的 `Coc --selftest`。
/// </summary>
public static class SelfTest
{
    public static async Task<int> Run()
    {
        var output = new StringBuilder();
        var failed = 0;

        void Line(string text)
        {
            Console.WriteLine(text);
            output.AppendLine(text);
        }

        void Check(string name, string got, string want)
        {
            var ok = got == want;
            if (!ok) failed++;
            Line($"{(ok ? "✓" : "✗")} {name}: {got}{(ok ? "" : "  (期望 " + want + ")")}");
        }

        Line("=== Coc 翻译 · Windows 自检 ===");
        Line($"系统：{Environment.OSVersion}  |  .NET {Environment.Version}  |  {(Environment.Is64BitProcess ? "x64" : "x86")}");
        Line($"数据目录：{AppPaths.SupportDir}");
        Line("");

        // ---- 文本处理 ----
        Check("拆分驼峰", TextProcessor.SplitIdentifier("getUserName"), "get user name");
        Check("拆分下划线", TextProcessor.SplitIdentifier("max_retry_count"), "max retry count");
        Check("普通句子不拆", TextProcessor.SplitIdentifier("hello world"), "hello world");
        Check("合并换行", TextProcessor.MergeLines("This is a long\nsentence that wraps.\n\nNew para-\ngraph here."),
            "This is a long sentence that wraps.\n\nNew paragraph here.");
        Check("合并中文换行", TextProcessor.MergeLines("这是第一行\n第二行"), "这是第一行第二行");

        // ---- 语言检测 ----
        Check("检测英文", LanguageDetector.Detect("The quick brown fox").Code(), "en");
        Check("检测中文", LanguageDetector.Detect("今天天气不错").Code(), "zh-Hans");
        Check("检测繁体", LanguageDetector.Detect("這個東西很好用").Code(), "zh-Hant");
        Check("检测日文", LanguageDetector.Detect("こんにちは、世界").Code(), "ja");
        Check("检测韩文", LanguageDetector.Detect("안녕하세요").Code(), "ko");
        Check("检测俄语", LanguageDetector.Detect("Привет, как дела").Code(), "ru");
        Check("检测法语", LanguageDetector.Detect("Bonjour, comment allez-vous aujourd'hui ?").Code(), "fr");

        // ---- 单词判定 ----
        Check("单词判定", TextProcessor.IsWordLike("serendipity").ToString().ToLowerInvariant(), "true");
        Check("句子判定", TextProcessor.IsWordLike("I like apples very much.").ToString().ToLowerInvariant(), "false");

        // ---- 接口地址拼接 ----
        string Ep(string baseUrl, string path) => Http.Endpoint(baseUrl, "https://x.com", path);
        Check("地址 deepseek", Ep("https://api.deepseek.com", "/v1/chat/completions"), "https://api.deepseek.com/v1/chat/completions");
        Check("地址 /v1", Ep("https://api.openai.com/v1/", "/v1/chat/completions"), "https://api.openai.com/v1/chat/completions");
        Check("地址 智谱 v4", Ep("https://open.bigmodel.cn/api/paas/v4", "/v1/chat/completions"), "https://open.bigmodel.cn/api/paas/v4/chat/completions");
        Check("地址 完整", Ep("http://localhost:11434/v1/chat/completions", "/v1/chat/completions"), "http://localhost:11434/v1/chat/completions");
        Check("地址 claude", Ep("https://api.anthropic.com", "/v1/messages"), "https://api.anthropic.com/v1/messages");

        // ---- 提示词 ----
        var cfg = new ServiceConfig
        {
            Type = ServiceType.OpenAi,
            Name = "t",
            UserPrompt = "Translate from {from} to {to}: {text}",
            WordPrompt = "Explain {text} in {to_zh}",
        };
        var req = new TranslateRequest { Text = "apple", From = Language.Auto, Detected = Language.En, To = Language.ZhHans, IsWord = true };
        Check("提示词-单词", PromptRenderer.Messages(cfg, req).User, "Explain apple in 简体中文");
        var req2 = new TranslateRequest { Text = "apple", From = Language.Auto, Detected = Language.En, To = Language.ZhHans, IsWord = false };
        Check("提示词-句子", PromptRenderer.Messages(cfg, req2).User, "Translate from English to Simplified Chinese: apple");

        // ---- AI 用途切换 ----
        var svc = ServiceConfig.MakeDefault(ServiceType.OpenAi);
        svc.Name = "DeepSeek · 解释 · 解释 · 解释";
        Purpose.ApplyPurpose(svc, PromptPreset.Explain);
        Check("切换用途-名称", svc.Name, "DeepSeek · 解释");
        Check("切换用途-提示词", $"{svc.UserPrompt == PromptPreset.Explain.User} {svc.ManualTrigger}", "True True");
        Check("匹配用途", PromptPreset.Match(svc)?.Id ?? "nil", "explain");
        Purpose.ApplyPurpose(svc, PromptPreset.Translate);
        Check("切回翻译", $"{svc.Name} {PromptPreset.Match(svc)?.Id ?? "nil"} {svc.ManualTrigger}", "DeepSeek translate False");
        Purpose.ApplyPurpose(svc, PromptPreset.Polish);
        Purpose.ApplyProvider(svc, ProviderPreset.Ai.First(p => p.Id == "kimi"));
        Check("切换服务商", $"{svc.Name} | {svc.BaseUrl}", "Kimi · 润色 | https://api.moonshot.cn/v1");

        // ---- 快捷键显示 ----
        Check("快捷键显示", KeyNames.Describe(VK.D, HotkeyModifiers.Alt), "Alt+D");
        Check("快捷键默认值", HotkeyActionInfo.DefaultCombo(HotkeyAction.Selection)?.Display ?? "nil", "Alt+D");

        // ---- OCR ----
        Line("");
        Line("OCR 可用语言：" + OcrService.AvailableLanguages());

        // ---- 朗读语音 ----
        try
        {
            var voices = new System.Speech.Synthesis.SpeechSynthesizer();
            var names = voices.GetInstalledVoices().Select(v => v.VoiceInfo.Name + "(" + v.VoiceInfo.Culture + ")");
            Line("已安装语音：" + string.Join("、", names));
            voices.Dispose();
        }
        catch (Exception ex) { Line("! 朗读不可用：" + ex.Message); }

        // ---- Google 连通性 ----
        Line("");
        var g = new TranslateRequest { Text = "Hello, world! How are you?", From = Language.Auto, Detected = Language.En, To = Language.ZhHans, IsWord = false };
        var start = DateTime.Now;
        try
        {
            var text = await TranslatorHub.TranslateAsync(ServiceConfig.MakeDefault(ServiceType.Google), g);
            Line($"✓ Google 翻译 ({(DateTime.Now - start).TotalSeconds:F2}s)：{text}");
        }
        catch (Exception ex)
        {
            Line("! Google 翻译失败（网络问题不影响其它功能）：" + ex.Message);
        }

        // ---- 模拟流式 ----
        var mock = Environment.GetEnvironmentVariable("COC_MOCK_BASE");
        if (!string.IsNullOrEmpty(mock))
        {
            var o = ServiceConfig.MakeDefault(ServiceType.OpenAi);
            o.BaseUrl = mock + "/v1";
            o.Enabled = true;
            var c = ServiceConfig.MakeDefault(ServiceType.Claude);
            c.BaseUrl = mock;
            c.ApiKey = "k";

            var reasoning = new StringBuilder();
            var text = new StringBuilder();
            try
            {
                await foreach (var ev in TranslatorHub.Stream(o, g))
                {
                    if (ev is TranslationEvent.Reasoning r) reasoning.Append(r.Text);
                    if (ev is TranslationEvent.Delta d) text.Append(d.Text);
                }
            }
            catch (Exception ex) { text.Append("ERR " + ex.Message); }
            Check("OpenAI 流式", text + "|" + reasoning, "你好,世界|思考");

            string claudeText;
            try { claudeText = await TranslatorHub.TranslateAsync(c, g); }
            catch (Exception ex) { claudeText = "ERR " + ex.Message; }
            Check("Claude 流式", claudeText, "Claude说你好");
        }

        Line("");
        Line(failed == 0 ? "全部通过" : $"{failed} 项失败");

        try { File.WriteAllText(Path.Combine(AppPaths.SupportDir, "selftest.txt"), output.ToString()); }
        catch { }

        return failed == 0 ? 0 : 1;
    }
}
