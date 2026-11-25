import Foundation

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
