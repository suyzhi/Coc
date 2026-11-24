import Foundation

public enum TranslateMode: String, Sendable {
    case selection, input, screenshot, clipboard, history

    public var title: String {
        switch self {
        case .selection: return "划词翻译"
        case .input: return "输入翻译"
        case .screenshot: return "截图翻译"
        case .clipboard: return "剪贴板翻译"
        case .history: return "历史记录"
        }
    }

    public var symbol: String {
        switch self {
        case .selection: return "character.cursor.ibeam"
        case .input: return "keyboard"
        case .screenshot: return "viewfinder"
        case .clipboard: return "doc.on.clipboard"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

public struct HistoryItem: Codable, Identifiable, Equatable, Sendable {
    public struct Result: Codable, Equatable, Sendable {
        public var service: String
        public var text: String

        public init(service: String, text: String) {
            self.service = service
            self.text = text
        }
    }

    public var id: UUID
    public var date: Date
    public var source: String
    public var from: Language
    public var to: Language
    public var results: [Result]
    public var favorite: Bool
    public var mode: String

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        source: String,
        from: Language,
        to: Language,
        results: [Result],
        favorite: Bool = false,
        mode: String = ""
    ) {
        self.id = id
        self.date = date
        self.source = source
        self.from = from
        self.to = to
        self.results = results
        self.favorite = favorite
        self.mode = mode
    }
}
