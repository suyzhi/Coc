import Foundation
import NaturalLanguage

/// 外部翻译服务、Vision OCR、语音合成与 NaturalLanguage 的语言代码映射。
public extension Language {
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
