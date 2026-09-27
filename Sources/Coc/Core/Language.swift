import Foundation
import NaturalLanguage

/// 应用内部统一使用的语言代码（基于 BCP-47 的简化形式）。
enum Language: String, CaseIterable, Codable, Identifiable {
    case auto
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en
    case ja
    case ko
    case fr
    case de
    case es
    case ru
    case it
    case pt
    case ar
    case th
    case vi
    case id
    case tr
    case nl
    case pl
    case uk

    var id: String { rawValue }

    /// 用于界面展示的中文名。
    var displayName: String {
        switch self {
        case .auto: return "自动检测"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁体中文"
        case .en: return "英语"
        case .ja: return "日语"
        case .ko: return "韩语"
        case .fr: return "法语"
        case .de: return "德语"
        case .es: return "西班牙语"
        case .ru: return "俄语"
        case .it: return "意大利语"
        case .pt: return "葡萄牙语"
        case .ar: return "阿拉伯语"
        case .th: return "泰语"
        case .vi: return "越南语"
        case .id: return "印尼语"
        case .tr: return "土耳其语"
        case .nl: return "荷兰语"
        case .pl: return "波兰语"
        case .uk: return "乌克兰语"
        }
    }

    /// 提供给大模型提示词的语言名（英文名更稳定）。
    var promptName: String {
        switch self {
        case .auto: return "auto-detected language"
        case .zhHans: return "Simplified Chinese"
        case .zhHant: return "Traditional Chinese"
        case .en: return "English"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .fr: return "French"
        case .de: return "German"
        case .es: return "Spanish"
        case .ru: return "Russian"
        case .it: return "Italian"
        case .pt: return "Portuguese"
        case .ar: return "Arabic"
        case .th: return "Thai"
        case .vi: return "Vietnamese"
        case .id: return "Indonesian"
        case .tr: return "Turkish"
        case .nl: return "Dutch"
        case .pl: return "Polish"
        case .uk: return "Ukrainian"
        }
    }

    static var concrete: [Language] { allCases.filter { $0 != .auto } }

    var googleCode: String {
        switch self {
        case .auto: return "auto"
        case .zhHans: return "zh-CN"
        case .zhHant: return "zh-TW"
        default: return rawValue
        }
    }

    var deeplSourceCode: String? {
        switch self {
        case .auto: return nil
        case .zhHans, .zhHant: return "ZH"
        default: return rawValue.uppercased()
        }
    }

    var deeplTargetCode: String {
        switch self {
        case .zhHans: return "ZH-HANS"
        case .zhHant: return "ZH-HANT"
        case .en: return "EN-US"
        case .pt: return "PT-BR"
        default: return rawValue.uppercased()
        }
    }

    /// Vision OCR 语言代码。
    var visionCode: String? {
        switch self {
        case .auto: return nil
        case .zhHans: return "zh-Hans"
        case .zhHant: return "zh-Hant"
        case .en: return "en-US"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .fr: return "fr-FR"
        case .de: return "de-DE"
        case .es: return "es-ES"
        case .ru: return "ru-RU"
        case .it: return "it-IT"
        case .pt: return "pt-BR"
        case .ar: return "ar-SA"
        case .th: return "th-TH"
        case .vi: return "vi-VT"
        case .uk: return "uk-UA"
        default: return nil
        }
    }

    /// 朗读语音使用的 locale。
    var speechCode: String {
        switch self {
        case .auto, .en: return "en-US"
        case .zhHans: return "zh-CN"
        case .zhHant: return "zh-TW"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        default: return rawValue
        }
    }

    static func from(nl: NLLanguage) -> Language? {
        switch nl {
        case .simplifiedChinese: return .zhHans
        case .traditionalChinese: return .zhHant
        case .english: return .en
        case .japanese: return .ja
        case .korean: return .ko
        case .french: return .fr
        case .german: return .de
        case .spanish: return .es
        case .russian: return .ru
        case .italian: return .it
        case .portuguese: return .pt
        case .arabic: return .ar
        case .thai: return .th
        case .vietnamese: return .vi
        case .indonesian: return .id
        case .turkish: return .tr
        case .dutch: return .nl
        case .polish: return .pl
        case .ukrainian: return .uk
        default: return nil
        }
    }

    static func from(googleCode code: String) -> Language? {
        switch code.lowercased() {
        case "zh-cn", "zh": return .zhHans
        case "zh-tw": return .zhHant
        default: return Language(rawValue: code.lowercased())
        }
    }
}

enum LanguageDetector {
    /// 本地快速检测语言；中文短文本时 NLLanguageRecognizer 偶有误判，这里加一个 CJK 字符比例兜底。
    static func detect(_ text: String) -> Language {
        let sample = String(text.prefix(500))
        let scalars = sample.unicodeScalars
        let han = scalars.filter { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }.count
        let kana = scalars.filter { (0x3040...0x30FF).contains($0.value) }.count
        let hangul = scalars.filter { (0xAC00...0xD7AF).contains($0.value) }.count
        let letters = scalars.filter { CharacterSet.letters.contains($0) }.count
        if kana > 0 && kana * 5 >= letters { return .ja }
        if hangul > 0 && hangul * 3 >= letters { return .ko }

        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.simplifiedChinese, .traditionalChinese, .english, .japanese, .korean,
                                           .french, .german, .spanish, .russian, .italian, .portuguese, .arabic,
                                           .thai, .vietnamese, .indonesian, .turkish, .dutch, .polish, .ukrainian]
        recognizer.processString(sample)
        if let dominant = recognizer.dominantLanguage, let lang = Language.from(nl: dominant) {
            if han > 0 && han * 3 >= letters && lang != .zhHant && lang != .ja { return .zhHans }
            return lang
        }
        if han > 0 { return .zhHans }
        return .en
    }
}
