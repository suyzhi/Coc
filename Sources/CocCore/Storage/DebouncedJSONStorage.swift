import Foundation

/// 负责本地 JSON 文件的防抖异步保存与原子写入。
@MainActor
public final class DebouncedJSONStorage<Value: Codable> {
    public let url: URL
    private let delay: TimeInterval
    private let makeEncoder: () -> JSONEncoder
    private let makeDecoder: () -> JSONDecoder
    private var saveWork: DispatchWorkItem?

    public init(
        url: URL,
        delay: TimeInterval,
        makeEncoder: @escaping () -> JSONEncoder = { JSONEncoder() },
        makeDecoder: @escaping () -> JSONDecoder = { JSONDecoder() }
    ) {
        self.url = url
        self.delay = delay
        self.makeEncoder = makeEncoder
        self.makeDecoder = makeDecoder
    }

    public func load() -> Value? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? makeDecoder().decode(Value.self, from: raw)
    }

    public func scheduleSave(_ valueProvider: @escaping @MainActor () -> Value) {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.saveNow(valueProvider())
            }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    public func saveNow(_ value: Value) {
        saveWork?.cancel()
        saveWork = nil
        if let raw = try? makeEncoder().encode(value) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? raw.write(to: url, options: .atomic)
        }
    }

    public func write(_ value: Value, to targetURL: URL) throws {
        try makeEncoder().encode(value).write(to: targetURL, options: .atomic)
    }

    public func read(from sourceURL: URL) throws -> Value {
        try makeDecoder().decode(Value.self, from: Data(contentsOf: sourceURL))
    }
}
