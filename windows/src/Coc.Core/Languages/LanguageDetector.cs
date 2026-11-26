using System.Text.RegularExpressions;

namespace Coc.Core.Languages;

/// <summary>
/// 本地离线快速语言检测（基于 Unicode 脚本分布、简繁特征字与拉丁语系词频/变音符特征）。
/// </summary>
public static partial class LanguageDetector
{
    private static readonly HashSet<char> TraditionalOnlyChars = new(
        "這為個來時會說國學發後經對開關點體當實機處問題與從還進過業種頭長義產現動問書話見裏裡應該讓給麼嗎嗎嗎誰請謝對起邊遠近門問聞電雲風馬鳥魚龍龜廣廳廠庫應慶懷戀戰戶報損據擔擁擇擊斷書會東業極樓權歡歲歸氣沒無熱愛為爾畫當發監盡眾禮稱穩節範簡籌系紅納紙級線練組細終結給統經綜維網緊總績繁織繼置羅美義習聞聯聽職聲肅腦臉臨舉興舊葉萬著蓋藏號衛裝製複見視覺觀覽解言計訊討記許設訪評詞試詩話該詳語誤說誰課調談請論諸講謝謹證識譯議護讀變讓讚貝負財責貴買費貼賀資賈賓賞賢賣質賴賺賽贊贈贏趕起趣足路跳踐踴身車軌軍軒軟較載輔輕輛輝輩輪輯輸轉辦辭農近返這通速造連進遊運過道達違遙適遭選遺避還邁鄉郵鄰鄭醫釋里重野量金針釣鈴銀銅銘銷鋁鋒錯錫錄錢錦鍵鍾鎮鏡長門閉開間閒閣閱隊陽陰陳陸際障隨隱雙雜離難雲電需震霜霞露靈青靜非面響頁頂項順須預頑頓領頭頻顆題額顏願類顧顯風飛食飯飲飾飽餅養餐餘馬駐駕驗驚骨高髮鬥鬧鬱鬼魚鮮鳥鳴鳳麗麥黃點黨齊龍"
    );

    private static readonly HashSet<char> SimplifiedOnlyChars = new(
        "这为个来时会说国学发后经对开关点体当实机处问题与从还进过业种头长义产现动书话见里应该让给么谁请谢边远近门闻电云风马鸟鱼龙龟广厅厂库应庆怀恋战户报损据担拥择击断东极楼权欢岁归气没无热爱尔画监尽众礼称稳节范简筹红纳纸级线练组细终结给统综维网紧总绩繁织继置罗习联听职声肃脑脸临举兴旧叶万着盖藏号卫装制复视觉观览计讯讨记许设访评词试诗该详语误课调谈论诸讲谨证识译议护读变赞贝负财责贵买费贴贺资贾宾赏贤卖质赖赚赛赠赢赶践踊车轨军轩软较载辅轻辆辉辈轮辑输转办辞农通连游运达违遥适选遗还迈乡邮邻郑医释钟镇镜闭间闲阁阅队阳阴陈陆际障随隐双杂离难需灵静响页顶项顺须预顽顿领频颗题额颜愿类顾显飞饭饮饰饱饼养餐余驻驾验惊发斗闹郁鲜鸣凤丽麦黄齐"
    );

    private static readonly Dictionary<Language, HashSet<string>> Stopwords = new()
    {
        [Language.En] = new(StringComparer.OrdinalIgnoreCase) { "the", "and", "is", "are", "was", "were", "that", "this", "with", "for", "from", "have", "has", "not", "you", "your", "can", "will", "about", "into" },
        [Language.Fr] = new(StringComparer.OrdinalIgnoreCase) { "le", "la", "les", "des", "une", "est", "sont", "dans", "pour", "avec", "que", "qui", "pas", "plus", "sur", "vous", "nous", "mais", "cette", "tout" },
        [Language.De] = new(StringComparer.OrdinalIgnoreCase) { "der", "die", "das", "und", "ist", "sind", "nicht", "mit", "ein", "eine", "auf", "für", "von", "den", "dem", "ich", "sie", "wir", "auch", "aber" },
        [Language.Es] = new(StringComparer.OrdinalIgnoreCase) { "el", "la", "los", "las", "que", "para", "por", "con", "una", "pero", "como", "más", "este", "esta", "todo", "está", "son", "del", "sus", "muy" },
        [Language.It] = new(StringComparer.OrdinalIgnoreCase) { "il", "lo", "gli", "della", "delle", "che", "sono", "anche", "questo", "questa", "per", "con", "una", "non", "più", "come", "tutto", "nel", "nella", "essere" },
        [Language.Pt] = new(StringComparer.OrdinalIgnoreCase) { "não", "uma", "com", "para", "dos", "das", "mais", "isso", "como", "está", "são", "muito", "também", "pelo", "pela", "você", "sobre", "entre", "ainda", "seu" },
        [Language.Nl] = new(StringComparer.OrdinalIgnoreCase) { "het", "een", "van", "voor", "met", "zijn", "niet", "dat", "ook", "naar", "maar", "aan", "door", "uit", "bij", "wordt", "deze", "heeft", "hun", "waar" },
        [Language.Id] = new(StringComparer.OrdinalIgnoreCase) { "yang", "dan", "tidak", "untuk", "dengan", "ini", "itu", "dari", "pada", "adalah", "dalam", "akan", "juga", "atau", "sudah", "bisa", "kami", "mereka", "saya", "lebih" },
        [Language.Tr] = new(StringComparer.OrdinalIgnoreCase) { "bir", "ve", "bu", "için", "ile", "olan", "olarak", "daha", "çok", "gibi", "ama", "veya", "kadar", "sonra", "ancak", "her", "var", "yok", "ben", "sen" },
        [Language.Pl] = new(StringComparer.OrdinalIgnoreCase) { "nie", "się", "jest", "jak", "ale", "tylko", "przez", "jego", "jej", "tym", "tego", "oraz", "może", "bardzo", "wszystko", "gdzie", "kiedy", "który", "która", "będzie" },
        [Language.Vi] = new(StringComparer.OrdinalIgnoreCase) { "của", "và", "các", "trong", "cho", "không", "một", "những", "được", "này", "người", "với", "như", "khi", "nhưng", "từ", "đã", "có", "là", "về" },
    };

    [GeneratedRegex(@"[\p{L}']+")]
    private static partial Regex WordRegex();

    public static Language Detect(string text)
    {
        if (string.IsNullOrWhiteSpace(text)) return Language.En;
        var sample = text.Length > 500 ? text[..500] : text;

        int han = 0, kana = 0, hangul = 0, cyrillic = 0, ukSpecial = 0, arabic = 0, thai = 0;
        int letters = 0, simpHits = 0, tradHits = 0;
        int viChars = 0, trChars = 0, plChars = 0, deChars = 0, frChars = 0, esChars = 0, ptChars = 0;

        foreach (var ch in sample)
        {
            if (char.IsLetter(ch)) letters++;

            if ((ch >= 0x4E00 && ch <= 0x9FFF) || (ch >= 0x3400 && ch <= 0x4DBF))
            {
                han++;
                if (SimplifiedOnlyChars.Contains(ch)) simpHits++;
                if (TraditionalOnlyChars.Contains(ch)) tradHits++;
            }
            else if (ch >= 0x3040 && ch <= 0x30FF)
            {
                kana++;
            }
            else if ((ch >= 0xAC00 && ch <= 0xD7AF) || (ch >= 0x1100 && ch <= 0x11FF))
            {
                hangul++;
            }
            else if (ch >= 0x0400 && ch <= 0x04FF)
            {
                cyrillic++;
                if (ch is 'ї' or 'Ї' or 'є' or 'Є' or 'і' or 'І' or 'ґ' or 'Ґ') ukSpecial++;
            }
            else if (ch >= 0x0600 && ch <= 0x06FF)
            {
                arabic++;
            }
            else if (ch >= 0x0E00 && ch <= 0x0E7F)
            {
                thai++;
            }
            else
            {
                switch (ch)
                {
                    case 'ă' or 'Ă' or 'đ' or 'Đ' or 'ơ' or 'Ơ' or 'ư' or 'Ư'
                        or (>= '\u1EA0' and <= '\u1EF9'):
                        viChars++;
                        break;
                    case 'ğ' or 'Ğ' or 'ı' or 'İ' or 'ş' or 'Ş':
                        trChars++;
                        break;
                    case 'ą' or 'Ą' or 'ć' or 'Ć' or 'ę' or 'Ę' or 'ł' or 'Ł' or 'ń' or 'Ń' or 'ś' or 'Ś' or 'ź' or 'Ź' or 'ż' or 'Ż':
                        plChars++;
                        break;
                    case 'ß' or 'ä' or 'Ä' or 'ö' or 'Ö' or 'ü' or 'Ü':
                        deChars++;
                        break;
                    case 'œ' or 'Œ' or 'à' or 'è' or 'ê' or 'î' or 'ô' or 'û' or 'é' or 'ç':
                        frChars++;
                        if (ch is 'ç') ptChars++;
                        break;
                    case 'ñ' or 'Ñ' or '¿' or '¡':
                        esChars++;
                        break;
                    case 'ã' or 'Ã' or 'õ' or 'Õ':
                        ptChars++;
                        break;
                }
            }
        }

        if (kana > 0 && kana * 5 >= Math.Max(1, letters)) return Language.Ja;
        if (hangul > 0 && hangul * 3 >= Math.Max(1, letters)) return Language.Ko;
        if (han > 0 && han * 3 >= Math.Max(1, letters))
        {
            return tradHits > simpHits * 2 && tradHits >= 2 ? Language.ZhHant : Language.ZhHans;
        }
        if (cyrillic > 0 && cyrillic * 3 >= Math.Max(1, letters))
        {
            return ukSpecial > 0 ? Language.Uk : Language.Ru;
        }
        if (arabic > 0 && arabic * 3 >= Math.Max(1, letters)) return Language.Ar;
        if (thai > 0 && thai * 3 >= Math.Max(1, letters)) return Language.Th;

        if (viChars >= 2) return Language.Vi;
        if (trChars >= 2) return Language.Tr;
        if (plChars >= 2) return Language.Pl;

        var scores = new Dictionary<Language, int>();
        foreach (var lang in Stopwords.Keys) scores[lang] = 0;

        scores[Language.Vi] += viChars * 4;
        scores[Language.Tr] += trChars * 4;
        scores[Language.Pl] += plChars * 4;
        scores[Language.De] += deChars * 2;
        scores[Language.Fr] += frChars;
        scores[Language.Es] += esChars * 4;
        scores[Language.Pt] += ptChars * 3;

        foreach (Match m in WordRegex().Matches(sample))
        {
            var word = m.Value;
            foreach (var (lang, words) in Stopwords)
            {
                if (words.Contains(word)) scores[lang] += 2;
            }
        }

        var best = scores.OrderByDescending(kv => kv.Value).First();
        if (best.Value >= 2) return best.Key;

        if (han > 0) return Language.ZhHans;
        return Language.En;
    }
}
