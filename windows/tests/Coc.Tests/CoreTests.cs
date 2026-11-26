using System.IO;
using System.Text.Json;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Core.Text;
using Xunit;

namespace Coc.Tests;

public sealed class CoreTests
{
    [Fact]
    public void LanguageFamilyAndTargetResolution()
    {
        Assert.True(Language.ZhHans.IsSameFamily(Language.ZhHant));
        Assert.True(Language.ZhHant.IsSameFamily(Language.ZhHans));
        Assert.False(Language.ZhHans.IsSameFamily(Language.En));

        Assert.Equal(Language.En, LanguageExtensions.ResolveTarget(Language.ZhHans, primary: Language.ZhHans, secondary: Language.En));
        Assert.Equal(Language.En, LanguageExtensions.ResolveTarget(Language.ZhHant, primary: Language.ZhHans, secondary: Language.En));
        Assert.Equal(Language.ZhHans, LanguageExtensions.ResolveTarget(Language.En, primary: Language.ZhHans, secondary: Language.En));
        Assert.Equal(Language.ZhHans, LanguageExtensions.ResolveTarget(Language.Ja, primary: Language.ZhHans, secondary: Language.En));
        Assert.Equal(Language.Fr, LanguageExtensions.ResolveTarget(Language.En, explicitTarget: Language.Fr, primary: Language.ZhHans, secondary: Language.En));

        Assert.Equal("zh-CN", Language.ZhHans.GoogleCode());
        Assert.Equal(Language.ZhHans, LanguageExtensions.FromGoogleCode("zh-CN"));
        Assert.Equal("EN-US", Language.En.DeepLTargetCode());
        Assert.Null(Language.Auto.DeepLSourceCode());
        Assert.Equal("ja-JP", Language.Ja.OcrCode());
        Assert.Equal("ko-KR", Language.Ko.SpeechCode());
        Assert.Equal("划词", TranslateMode.Selection.ShortTitle());
        Assert.Equal("local.sdf2014.coc", AppPaths.AppId);
    }

    [Fact]
    public void LanguageDetection()
    {
        Assert.Equal(Language.En, LanguageDetector.Detect("The quick brown fox"));
        Assert.Equal(Language.ZhHans, LanguageDetector.Detect("今天天气不错"));
        Assert.Equal(Language.Ja, LanguageDetector.Detect("こんにちは、世界"));
        Assert.Equal(Language.Ko, LanguageDetector.Detect("안녕하세요"));
        Assert.Equal(Language.Ru, LanguageDetector.Detect("Привет, как дела?"));
    }

    [Fact]
    public void TextProcessing()
    {
        Assert.Equal("get user name", TextProcessor.SplitIdentifier("getUserName"));
        Assert.Equal("max retry count", TextProcessor.SplitIdentifier("max_retry_count"));
        Assert.Equal("kebab case name", TextProcessor.SplitIdentifier("kebab-case-name"));
        Assert.Equal("hello world", TextProcessor.SplitIdentifier("hello world"));

        var mergedEn = TextProcessor.MergeLines("This is a long\nsentence that wraps.\n\nNew para-\ngraph here.");
        Assert.Equal("This is a long sentence that wraps.\n\nNew paragraph here.", mergedEn);
        Assert.Equal("这是第一行第二行", TextProcessor.MergeLines("这是第一行\n第二行"));

        Assert.True(TextProcessor.IsWordLike("serendipity"));
        Assert.True(TextProcessor.IsWordLike("苹果"));
        Assert.False(TextProcessor.IsWordLike("I like apples very much."));
        Assert.False(TextProcessor.IsWordLike("line1\nline2"));

        var prepared = TextProcessor.Prepare("  getUserName  ", trimWhitespace: true, splitIdentifiers: true, mergeLineBreaks: false);
        Assert.Equal("get user name", prepared);
    }

    [Fact]
    public void ServiceConfigAndPresets()
    {
        var svc = ServiceConfig.MakeDefault(ServiceType.OpenAI);
        svc.Name = "DeepSeek · 解释 · 解释";
        svc.ApplyPurpose(PromptPreset.Explain);
        Assert.Equal("DeepSeek · 解释", svc.Name);
        Assert.Equal(PromptPreset.Explain.User, svc.UserPrompt);
        Assert.True(svc.ManualTrigger);
        Assert.Equal("explain", PromptPreset.Match(svc)?.Id);

        svc.ApplyPurpose(PromptPreset.Translate);
        Assert.Equal("DeepSeek", svc.Name);
        Assert.Equal("translate", PromptPreset.Match(svc)?.Id);
        Assert.False(svc.ManualTrigger);

        svc.ApplyPurpose(PromptPreset.Polish);
        var kimi = ProviderPreset.AI.First(p => p.Id == "kimi");
        svc.ApplyProvider(kimi);
        Assert.Equal("Kimi · 润色", svc.Name);
        Assert.Equal("https://api.moonshot.cn/v1", svc.BaseUrl);

        // 缺字段 JSON 也能正常解码并填充默认值
        var decoded = JsonSerializer.Deserialize<SettingsData>("{}", DebouncedJsonStorage<SettingsData>.DefaultOptions())!;
        decoded.NormalizeAfterLoad();
        Assert.Equal(Language.ZhHans, decoded.PrimaryLanguage);
        Assert.Equal(Language.En, decoded.SecondaryLanguage);
        Assert.NotEmpty(decoded.Services);
    }

    [Fact]
    public void DebouncedStorageAndSettingsRoundTrip()
    {
        var dir = Path.Combine(Path.GetTempPath(), $"coc-test-settings-{Guid.NewGuid():N}");
        try
        {
            var file = Path.Combine(dir, "settings.json");
            var exported = Path.Combine(dir, "exported.json");

            var settings = new AppSettings(file);
            settings.Data.FontSize = 18;
            settings.Data.SplitCompareMode = true;
            settings.SaveNow();

            var reloaded = new AppSettings(file);
            Assert.Equal(18, reloaded.Data.FontSize);
            Assert.True(reloaded.Data.SplitCompareMode);

            reloaded.ExportSettings(exported);
            var imported = new AppSettings(Path.Combine(dir, "other.json"));
            imported.ImportSettings(exported);
            Assert.Equal(18, imported.Data.FontSize);
            Assert.True(imported.Data.SplitCompareMode);
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
        }
    }

    [Fact]
    public void HistoryStoreBehavior()
    {
        var tmp = Path.Combine(Path.GetTempPath(), $"coc-test-history-{Guid.NewGuid():N}.json");
        try
        {
            var store = new HistoryStore(tmp);
            var first = new HistoryItem
            {
                Source = "hello",
                From = Language.En,
                To = Language.ZhHans,
                Results = [new("Google", "你好")]
            };
            store.Upsert(first, enabled: true, limit: 2);
            store.SetFavorite(first.Id, true);
            Assert.True(store.IsFavorite(first.Id));

            // 相同原文再次插入时应去重并保留收藏状态
            var dup = new HistoryItem
            {
                Source = "hello",
                From = Language.En,
                To = Language.ZhHans,
                Results = [new("Google", "你好！")]
            };
            store.Upsert(dup, enabled: true, limit: 2);
            Assert.Single(store.Items);
            Assert.True(store.Items[0].Favorite);

            // 超出 limit 时优先淘汰非收藏条目
            store.Upsert(new HistoryItem { Source = "world", From = Language.En, To = Language.ZhHans, Results = [new("Google", "世界")] }, true, 2);
            store.Upsert(new HistoryItem { Source = "windows", From = Language.En, To = Language.ZhHans, Results = [new("Google", "视窗")] }, true, 2);
            Assert.Equal(2, store.Items.Count);
            Assert.Contains(store.Items, x => x.Source == "hello" && x.Favorite);
            Assert.Contains(store.Items, x => x.Source == "windows");

            var md = store.ExportMarkdown(store.Items);
            Assert.Contains("# Coc 翻译记录", md);
            Assert.Contains("⭐️ ", md);
            Assert.Contains("> hello", md);

            var jsonBytes = store.ExportJson(store.Items);
            var decoded = JsonSerializer.Deserialize<List<HistoryItem>>(jsonBytes, DebouncedJsonStorage<List<HistoryItem>>.DefaultOptions());
            Assert.NotNull(decoded);
            Assert.Equal(2, decoded!.Count);
        }
        finally
        {
            if (File.Exists(tmp)) File.Delete(tmp);
        }
    }
}
