using System.Text.Json;
using System.Text.Json.Serialization;

namespace Coc.Core.Languages;

/// <summary>
/// 应用内部统一使用的语言代码（基于 BCP-47 的简化形式）。
/// </summary>
[JsonConverter(typeof(LanguageJsonConverter))]
public enum Language
{
    Auto,
    ZhHans,
    ZhHant,
    En,
    Ja,
    Ko,
    Fr,
    De,
    Es,
    Ru,
    It,
    Pt,
    Ar,
    Th,
    Vi,
    Id,
    Tr,
    Nl,
    Pl,
    Uk
}

public static class LanguageExtensions
{
    public static readonly IReadOnlyList<Language> All = Enum.GetValues<Language>();

    public static readonly IReadOnlyList<Language> Concrete =
        All.Where(l => l != Language.Auto).ToArray();

    public static string ToRawValue(this Language lang) => lang switch
    {
        Language.Auto => "auto",
        Language.ZhHans => "zh-Hans",
        Language.ZhHant => "zh-Hant",
        Language.En => "en",
        Language.Ja => "ja",
        Language.Ko => "ko",
        Language.Fr => "fr",
        Language.De => "de",
        Language.Es => "es",
        Language.Ru => "ru",
        Language.It => "it",
        Language.Pt => "pt",
        Language.Ar => "ar",
        Language.Th => "th",
        Language.Vi => "vi",
        Language.Id => "id",
        Language.Tr => "tr",
        Language.Nl => "nl",
        Language.Pl => "pl",
        Language.Uk => "uk",
        _ => "auto"
    };

    public static Language? FromRawValue(string? value) => value?.Trim() switch
    {
        "auto" => Language.Auto,
        "zh-Hans" or "zh-hans" or "zh-CN" or "zh-cn" or "zh" => Language.ZhHans,
        "zh-Hant" or "zh-hant" or "zh-TW" or "zh-tw" or "zh-HK" => Language.ZhHant,
        "en" or "en-US" or "en-GB" => Language.En,
        "ja" or "ja-JP" => Language.Ja,
        "ko" or "ko-KR" => Language.Ko,
        "fr" or "fr-FR" => Language.Fr,
        "de" or "de-DE" => Language.De,
        "es" or "es-ES" => Language.Es,
        "ru" or "ru-RU" => Language.Ru,
        "it" or "it-IT" => Language.It,
        "pt" or "pt-BR" or "pt-PT" => Language.Pt,
        "ar" or "ar-SA" => Language.Ar,
        "th" or "th-TH" => Language.Th,
        "vi" or "vi-VN" => Language.Vi,
        "id" or "id-ID" => Language.Id,
        "tr" or "tr-TR" => Language.Tr,
        "nl" or "nl-NL" => Language.Nl,
        "pl" or "pl-PL" => Language.Pl,
        "uk" or "uk-UA" => Language.Uk,
        _ => null
    };

    /// <summary>用于界面展示的中文名。</summary>
    public static string DisplayName(this Language lang) => lang switch
    {
        Language.Auto => "自动检测",
        Language.ZhHans => "简体中文",
        Language.ZhHant => "繁体中文",
        Language.En => "英语",
        Language.Ja => "日语",
        Language.Ko => "韩语",
        Language.Fr => "法语",
        Language.De => "德语",
        Language.Es => "西班牙语",
        Language.Ru => "俄语",
        Language.It => "意大利语",
        Language.Pt => "葡萄牙语",
        Language.Ar => "阿拉伯语",
        Language.Th => "泰语",
        Language.Vi => "越南语",
        Language.Id => "印尼语",
        Language.Tr => "土耳其语",
        Language.Nl => "荷兰语",
        Language.Pl => "波兰语",
        Language.Uk => "乌克兰语",
        _ => "自动检测"
    };

    /// <summary>提供给大模型提示词的语言名（英文名更稳定）。</summary>
    public static string PromptName(this Language lang) => lang switch
    {
        Language.Auto => "auto-detected language",
        Language.ZhHans => "Simplified Chinese",
        Language.ZhHant => "Traditional Chinese",
        Language.En => "English",
        Language.Ja => "Japanese",
        Language.Ko => "Korean",
        Language.Fr => "French",
        Language.De => "German",
        Language.Es => "Spanish",
        Language.Ru => "Russian",
        Language.It => "Italian",
        Language.Pt => "Portuguese",
        Language.Ar => "Arabic",
        Language.Th => "Thai",
        Language.Vi => "Vietnamese",
        Language.Id => "Indonesian",
        Language.Tr => "Turkish",
        Language.Nl => "Dutch",
        Language.Pl => "Polish",
        Language.Uk => "Ukrainian",
        _ => "auto-detected language"
    };

    /// <summary>判断两种语言是否属于同一语族（简体中文与繁体中文视为同一语族）。</summary>
    public static bool IsSameFamily(this Language lang, Language other)
    {
        if (lang == other) return true;
        return (lang is Language.ZhHans or Language.ZhHant)
            && (other is Language.ZhHans or Language.ZhHant);
    }

    /// <summary>当目标语言为自动时，根据源语言与首选/次选语言决定目标语言。</summary>
    public static Language ResolveTarget(
        Language source,
        Language explicitTarget = Language.Auto,
        Language primary = Language.ZhHans,
        Language secondary = Language.En)
    {
        if (explicitTarget != Language.Auto) return explicitTarget;
        return source.IsSameFamily(primary) ? secondary : primary;
    }

    public static string GoogleCode(this Language lang) => lang switch
    {
        Language.Auto => "auto",
        Language.ZhHans => "zh-CN",
        Language.ZhHant => "zh-TW",
        _ => lang.ToRawValue()
    };

    public static string BingCode(this Language lang) => lang switch
    {
        Language.Auto => "",
        Language.ZhHans => "zh-Hans",
        Language.ZhHant => "zh-Hant",
        _ => lang.ToRawValue()
    };

    public static string? DeepLSourceCode(this Language lang) => lang switch
    {
        Language.Auto => null,
        Language.ZhHans or Language.ZhHant => "ZH",
        _ => lang.ToRawValue().ToUpperInvariant()
    };

    public static string DeepLTargetCode(this Language lang) => lang switch
    {
        Language.ZhHans => "ZH-HANS",
        Language.ZhHant => "ZH-HANT",
        Language.En => "EN-US",
        Language.Pt => "PT-BR",
        _ => lang.ToRawValue().ToUpperInvariant()
    };

    /// <summary>Windows OCR 语言标签（兼容 macOS VisionCode 字段）。</summary>
    public static string? OcrCode(this Language lang) => lang switch
    {
        Language.Auto => null,
        Language.ZhHans => "zh-Hans",
        Language.ZhHant => "zh-Hant",
        Language.En => "en-US",
        Language.Ja => "ja-JP",
        Language.Ko => "ko-KR",
        Language.Fr => "fr-FR",
        Language.De => "de-DE",
        Language.Es => "es-ES",
        Language.Ru => "ru-RU",
        Language.It => "it-IT",
        Language.Pt => "pt-BR",
        Language.Ar => "ar-SA",
        Language.Th => "th-TH",
        Language.Vi => "vi-VN",
        Language.Uk => "uk-UA",
        Language.Nl => "nl-NL",
        Language.Pl => "pl-PL",
        Language.Tr => "tr-TR",
        _ => null
    };

    /// <summary>朗读语音使用的 BCP-47 Locale。</summary>
    public static string SpeechCode(this Language lang) => lang switch
    {
        Language.Auto or Language.En => "en-US",
        Language.ZhHans => "zh-CN",
        Language.ZhHant => "zh-TW",
        Language.Ja => "ja-JP",
        Language.Ko => "ko-KR",
        Language.Fr => "fr-FR",
        Language.De => "de-DE",
        Language.Es => "es-ES",
        Language.Ru => "ru-RU",
        Language.It => "it-IT",
        Language.Pt => "pt-BR",
        Language.Ar => "ar-SA",
        Language.Th => "th-TH",
        Language.Vi => "vi-VN",
        Language.Id => "id-ID",
        Language.Tr => "tr-TR",
        Language.Nl => "nl-NL",
        Language.Pl => "pl-PL",
        Language.Uk => "uk-UA",
        _ => "en-US"
    };

    public static Language? FromGoogleCode(string code) => code.ToLowerInvariant() switch
    {
        "zh-cn" or "zh" => Language.ZhHans,
        "zh-tw" => Language.ZhHant,
        var s => FromRawValue(s)
    };
}

public sealed class LanguageJsonConverter : JsonConverter<Language>
{
    public override Language Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        var raw = reader.GetString();
        return LanguageExtensions.FromRawValue(raw) ?? Language.Auto;
    }

    public override void Write(Utf8JsonWriter writer, Language value, JsonSerializerOptions options)
    {
        writer.WriteStringValue(value.ToRawValue());
    }
}
