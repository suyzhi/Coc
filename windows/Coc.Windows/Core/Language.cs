using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Coc.Core;

/// <summary>应用内部统一使用的语言代码（基于 BCP-47 的简化形式），与 macOS 版完全一致。</summary>
public enum Language
{
    Auto, ZhHans, ZhHant, En, Ja, Ko, Fr, De, Es, Ru, It, Pt, Ar, Th, Vi, Id, Tr, Nl, Pl, Uk
}

public sealed class LanguageConverter : JsonConverter<Language>
{
    public override Language Read(ref Utf8JsonReader reader, Type t, JsonSerializerOptions o)
        => Lang.FromCode(reader.GetString());
    public override void Write(Utf8JsonWriter writer, Language value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.Code());
}

public static class Lang
{
    public static readonly Language[] Concrete =
    [
        Language.ZhHans, Language.ZhHant, Language.En, Language.Ja, Language.Ko, Language.Fr, Language.De,
        Language.Es, Language.Ru, Language.It, Language.Pt, Language.Ar, Language.Th, Language.Vi, Language.Id,
        Language.Tr, Language.Nl, Language.Pl, Language.Uk
    ];

    public static string Code(this Language l) => l switch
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
        _ => "auto",
    };

    public static Language FromCode(string? code)
    {
        switch (code?.ToLowerInvariant())
        {
            case null or "" or "auto": return Language.Auto;
            case "zh-hans" or "zh-cn" or "zh": return Language.ZhHans;
            case "zh-hant" or "zh-tw" or "zh-hk": return Language.ZhHant;
            case "en" or "en-us" or "en-gb": return Language.En;
            case "ja" or "ja-jp": return Language.Ja;
            case "ko" or "ko-kr": return Language.Ko;
            case "fr": return Language.Fr;
            case "de": return Language.De;
            case "es": return Language.Es;
            case "ru": return Language.Ru;
            case "it": return Language.It;
            case "pt": return Language.Pt;
            case "ar": return Language.Ar;
            case "th": return Language.Th;
            case "vi": return Language.Vi;
            case "id": return Language.Id;
            case "tr": return Language.Tr;
            case "nl": return Language.Nl;
            case "pl": return Language.Pl;
            case "uk": return Language.Uk;
            default:
                var span = code.AsSpan();
                if (span.Length >= 2)
                {
                    var two = span[..2].ToString().ToLowerInvariant();
                    foreach (var l in Concrete) if (l.Code() == two) return l;
                }
                return Language.Auto;
        }
    }

    /// <summary>用于界面展示的中文名。</summary>
    public static string DisplayName(this Language l) => l switch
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
        _ => "自动检测",
    };

    /// <summary>提供给大模型提示词的语言名（英文名更稳定）。</summary>
    public static string PromptName(this Language l) => l switch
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
        _ => "auto-detected language",
    };

    public static string GoogleCode(this Language l) => l switch
    {
        Language.Auto => "auto",
        Language.ZhHans => "zh-CN",
        Language.ZhHant => "zh-TW",
        _ => l.Code(),
    };

    public static string? DeepLSourceCode(this Language l) => l switch
    {
        Language.Auto => null,
        Language.ZhHans or Language.ZhHant => "ZH",
        _ => l.Code().ToUpperInvariant(),
    };

    public static string DeepLTargetCode(this Language l) => l switch
    {
        Language.ZhHans => "ZH-HANS",
        Language.ZhHant => "ZH-HANT",
        Language.En => "EN-US",
        Language.Pt => "PT-BR",
        _ => l.Code().ToUpperInvariant(),
    };

    /// <summary>Microsoft Translator 的 API 语言代码。</summary>
    public static string MsCode(this Language l) => l switch
    {
        Language.Auto => "",
        Language.ZhHans => "zh-Hans",
        Language.ZhHant => "zh-Hant",
        _ => l.Code(),
    };

    /// <summary>Windows.Media.Ocr 语言代码。</summary>
    public static string? OcrCode(this Language l) => l switch
    {
        Language.Auto => null,
        Language.ZhHans => "zh-Hans-CN",
        Language.ZhHant => "zh-Hant-TW",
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
        Language.Id => "id-ID",
        Language.Nl => "nl-NL",
        Language.Pl => "pl-PL",
        Language.Tr => "tr-TR",
        Language.Uk => "uk-UA",
        _ => null,
    };

    /// <summary>朗读语音使用的 locale。</summary>
    public static string SpeechCode(this Language l) => l switch
    {
        Language.Auto or Language.En => "en-US",
        Language.ZhHans => "zh-CN",
        Language.ZhHant => "zh-TW",
        Language.Ja => "ja-JP",
        Language.Ko => "ko-KR",
        _ => l.Code(),
    };
}

/// <summary>本地语言检测。Windows 上 .NET 没有 NLLanguageRecognizer 的等价物，这里用脚本判定 + 停用词打分。</summary>
public static class LanguageDetector
{
    public static Language Detect(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return Language.En;
        var sample = text.Length > 500 ? text[..500] : text;

        int han = 0, kana = 0, hangul = 0, cyrillic = 0, arabic = 0, thai = 0, latin = 0, letters = 0;
        int zhTrad = 0, zhSimp = 0, ukOnly = 0, ruOnly = 0, viMark = 0, trOnly = 0, plOnly = 0, deOnly = 0;

        foreach (var ch in sample)
        {
            int v = ch;
            if (v is >= 0x4E00 and <= 0x9FFF || v is >= 0x3400 and <= 0x4DBF || v is >= 0xF900 and <= 0xFAFF) { han++; letters++; }
            else if (v is >= 0x3040 and <= 0x30FF || v is >= 0x31F0 and <= 0x31FF) { kana++; letters++; }
            else if (v is >= 0xAC00 and <= 0xD7AF) { hangul++; letters++; }
            else if (v is >= 0x0400 and <= 0x04FF) { cyrillic++; letters++; }
            else if (v is >= 0x0600 and <= 0x06FF || v is >= 0x0750 and <= 0x077F) { arabic++; letters++; }
            else if (v is >= 0x0E00 and <= 0x0E7F) { thai++; letters++; }
            else if (char.IsLetter(ch)) { latin++; letters++; }

            if (TraditionalOnly.Contains(ch)) zhTrad++;
            else if (SimplifiedOnly.Contains(ch)) zhSimp++;
            if ("іїєґІЇЄҐ".Contains(ch)) ukOnly++;
            else if ("ыэъЫЭЪёЁ".Contains(ch)) ruOnly++;
            if ("ăâêôơưđĂÂÊÔƠƯĐạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ".Contains(ch)) viMark++;
            if ("ığşİĞŞ".Contains(ch)) trOnly++;
            if ("łŁąĄęĘżŻźŹśŚćĆńŃ".Contains(ch)) plOnly++;
            if (ch == 'ß') deOnly++;
        }

        if (letters == 0) return Language.En;
        if (kana > 0 && kana * 5 >= letters) return Language.Ja;
        if (hangul > 0 && hangul * 3 >= letters) return Language.Ko;
        if (thai > 0 && thai * 3 >= letters) return Language.Th;
        if (arabic > 0 && arabic * 3 >= letters) return Language.Ar;
        if (cyrillic > 0 && cyrillic * 3 >= letters) return ukOnly >= ruOnly && ukOnly > 0 ? Language.Uk : Language.Ru;
        if (han > 0 && han * 3 >= letters) return zhTrad > zhSimp ? Language.ZhHant : Language.ZhHans;
        if (han > 0) return zhTrad > zhSimp ? Language.ZhHant : Language.ZhHans;

        if (viMark > 0) return Language.Vi;
        if (trOnly > 0) return Language.Tr;
        if (plOnly > 0) return Language.Pl;
        if (deOnly > 0) return Language.De;

        return ScoreLatin(sample);
    }

    private static readonly HashSet<char> TraditionalOnly = new("這個們沒說對時會學國體後點為麼開關讓誰嗎呢著與從還經過來對無聲義處實際麼".ToCharArray());
    private static readonly HashSet<char> SimplifiedOnly = new("这个们没说对时会学国体后点为么开关让谁吗呢着与从还经过来对无声义处实际".ToCharArray());

    private static readonly Dictionary<Language, string[]> Stopwords = new()
    {
        [Language.En] = ["the", "of", "and", "to", "in", "is", "that", "it", "for", "was", "with", "as", "his", "on", "be", "at", "by", "this", "had", "not", "are", "but", "from", "or", "have", "an", "they", "which", "you", "were", "her", "all", "she", "there", "would", "their", "we", "him", "been", "has", "when", "who", "will", "more", "no", "if", "out", "so", "what", "up", "than", "into", "them", "can", "only", "other", "new", "some", "these", "then", "how", "our", "i", "a", "do", "does", "my", "your"],
        [Language.Fr] = ["le", "la", "les", "de", "des", "du", "un", "une", "et", "est", "que", "qui", "dans", "pour", "pas", "sur", "avec", "plus", "par", "ce", "cette", "sont", "au", "aux", "il", "elle", "nous", "vous", "ils", "elles", "je", "tu", "mais", "ou", "où", "donc", "car", "ne", "se", "sa", "son", "ses", "être", "avoir", "fait", "tout", "comme", "aussi", "très", "bien"],
        [Language.De] = ["der", "die", "das", "und", "ist", "von", "den", "zu", "mit", "sich", "des", "auf", "für", "nicht", "ein", "eine", "als", "auch", "es", "an", "werden", "aus", "er", "hat", "dass", "sie", "nach", "wird", "bei", "noch", "wie", "einem", "einen", "einer", "über", "so", "zum", "war", "haben", "nur", "oder", "aber", "vor", "zur", "bis", "mehr", "durch", "man", "wir", "ich", "du", "kann", "muss"],
        [Language.Es] = ["el", "la", "los", "las", "de", "del", "un", "una", "unos", "y", "es", "que", "en", "para", "no", "por", "con", "más", "se", "su", "al", "como", "pero", "sus", "le", "ya", "o", "este", "sí", "porque", "esta", "entre", "cuando", "muy", "sin", "sobre", "también", "me", "hasta", "hay", "donde", "quien", "desde", "todo", "nos", "durante", "todos", "uno", "les", "ni", "contra", "otros", "ese", "eso", "ante", "ellos", "e", "esto", "mí", "antes"],
        [Language.It] = ["il", "lo", "la", "i", "gli", "le", "di", "del", "un", "una", "uno", "e", "è", "che", "in", "per", "non", "con", "più", "su", "si", "come", "ma", "sono", "anche", "questo", "questa", "da", "al", "dei", "delle", "della", "nel", "nella", "gli", "se", "ci", "ha", "hanno", "essere", "stato", "tutto", "molto", "loro", "noi", "io", "tu", "quando", "dove"],
        [Language.Pt] = ["o", "a", "os", "as", "de", "do", "da", "dos", "das", "um", "uma", "e", "é", "que", "em", "para", "não", "por", "com", "mais", "se", "ao", "como", "mas", "foi", "ser", "tem", "à", "seu", "sua", "ou", "quando", "muito", "nos", "já", "está", "eu", "também", "só", "pelo", "pela", "até", "isso", "ela", "entre", "depois", "sem", "mesmo", "aos", "ter"],
        [Language.Nl] = ["de", "het", "een", "en", "van", "is", "in", "dat", "op", "te", "zijn", "met", "voor", "niet", "aan", "er", "om", "ook", "als", "dan", "maar", "bij", "of", "uit", "nog", "worden", "door", "naar", "heeft", "wordt", "kan", "deze", "was", "wij", "ik", "hij", "zij", "ze", "je", "meer", "geen", "wel", "tot", "over"],
        [Language.Id] = ["yang", "dan", "di", "itu", "dengan", "untuk", "tidak", "ini", "dari", "dalam", "akan", "pada", "juga", "saya", "ke", "karena", "tersebut", "bisa", "ada", "mereka", "lebih", "kata", "tahun", "sudah", "harus", "adalah", "atau", "oleh", "kami", "kita", "anda", "tapi", "saat", "setelah", "hanya", "seperti", "satu"],
    };

    private static Language ScoreLatin(string sample)
    {
        var tokens = Tokenize(sample);
        if (tokens.Count == 0) return Language.En;
        Language best = Language.En;
        double bestScore = 0;
        foreach (var (lang, words) in Stopwords)
        {
            var set = new HashSet<string>(words);
            double score = 0;
            foreach (var t in tokens)
            {
                if (set.Contains(t)) score += t.Length >= 4 ? 1.4 : 1.0;
                else if (t.Length >= 6) score += 0.02;   // 微弱的长词偏置，避免全 0
            }
            score /= Math.Sqrt(tokens.Count);
            if (score > bestScore) { bestScore = score; best = lang; }
        }
        return best;
    }

    private static List<string> Tokenize(string s)
    {
        var list = new List<string>();
        var sb = new StringBuilder();
        foreach (var ch in s)
        {
            if (char.IsLetter(ch)) sb.Append(char.ToLowerInvariant(ch));
            else { if (sb.Length > 0) { list.Add(sb.ToString()); sb.Clear(); } }
            if (list.Count > 400) break;
        }
        if (sb.Length > 0) list.Add(sb.ToString());
        return list;
    }
}
