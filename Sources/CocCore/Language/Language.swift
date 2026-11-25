import Foundation

/// 应用内部统一使用的语言代码（基于 BCP-47 的简化形式）。
public enum Language: String, CaseIterable, Codable, Identifiable, Sendable {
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

    public var id: String { rawValue }

    /// 用于界面展示的中文名。
    public var displayName: String {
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
    public var promptName: String {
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

    public static var concrete: [Language] { allCases.filter { $0 != .auto } }

    /// 判断两种语言是否属于同一语族（简体中文与繁体中文视为同一语族）。
    public func isSameFamily(as other: Language) -> Bool {
        let zh: Set<Language> = [.zhHans, .zhHant]
        return self == other || (zh.contains(self) && zh.contains(other))
    }

    /// 当目标语言为自动时，根据源语言与首选/次选语言决定目标语言。
    public static func resolveTarget(
        for source: Language,
        explicitTarget: Language = .auto,
        primary: Language,
        secondary: Language
    ) -> Language {
        if explicitTarget != .auto { return explicitTarget }
        return source.isSameFamily(as: primary) ? secondary : primary
    }
}
