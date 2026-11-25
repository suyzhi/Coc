import Foundation
import Combine

public enum WindowPosition: String, Codable, CaseIterable, Identifiable, Sendable {
    case mouse, center, last
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .mouse: return "跟随鼠标"
        case .center: return "屏幕中上方"
        case .last: return "上次关闭的位置"
        }
    }
}

/// 所有可持久化的设置。字段均给默认值，旧版本配置缺字段时也能正常解码。
public struct SettingsData: Codable, Equatable, Sendable {
    public var services: [ServiceConfig] = [
        .makeDefault(.google),
        .makeDefault(.apple),
        { var s = ServiceConfig.makeDefault(.openai); s.enabled = false; return s }(),
    ]
    public var hotkeys: [String: KeyCombo] = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { a in a.defaultCombo.map { (a.rawValue, $0) } })
    public var primaryLanguage: Language = .zhHans
    public var secondaryLanguage: Language = .en
    public var windowPosition: WindowPosition = .mouse
    public var inputWindowPosition: WindowPosition = .center
    public var windowWidth: Double = 520
    public var maxWindowHeight: Double = 680
    public var fontSize: Double = 14
    public var splitCompareMode = false
    public var autoCopyFirstResult = false
    public var closeOnDeactivate = true
    public var mergeLineBreaks = false
    public var splitIdentifiers = true
    public var trimWhitespace = true
    public var useCopyFallback = true
    public var showSourceWhenSelecting = true
    public var keepInputOnReopen = false
    public var historyEnabled = true
    public var historyLimit = 1000
    public var ocrMergeParagraphs = true
    public var ocrLanguages: [Language] = [.zhHans, .en, .ja]
    public var ocrShowHUD = true
    public var statusClickOpensInput = true
    public var onboarded = false
    public var lastWindowOrigin: [Double]? = nil

    public init() {}

    public init(from decoder: Decoder) throws {
        let d = SettingsData()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)).flatMap { $0 } ?? def }
        services = v(.services, d.services)
        hotkeys = v(.hotkeys, d.hotkeys)
        primaryLanguage = v(.primaryLanguage, d.primaryLanguage)
        secondaryLanguage = v(.secondaryLanguage, d.secondaryLanguage)
        windowPosition = v(.windowPosition, d.windowPosition)
        inputWindowPosition = v(.inputWindowPosition, d.inputWindowPosition)
        windowWidth = v(.windowWidth, d.windowWidth)
        maxWindowHeight = v(.maxWindowHeight, d.maxWindowHeight)
        fontSize = v(.fontSize, d.fontSize)
        splitCompareMode = v(.splitCompareMode, d.splitCompareMode)
        autoCopyFirstResult = v(.autoCopyFirstResult, d.autoCopyFirstResult)
        closeOnDeactivate = v(.closeOnDeactivate, d.closeOnDeactivate)
        mergeLineBreaks = v(.mergeLineBreaks, d.mergeLineBreaks)
        splitIdentifiers = v(.splitIdentifiers, d.splitIdentifiers)
        trimWhitespace = v(.trimWhitespace, d.trimWhitespace)
        useCopyFallback = v(.useCopyFallback, d.useCopyFallback)
        showSourceWhenSelecting = v(.showSourceWhenSelecting, d.showSourceWhenSelecting)
        keepInputOnReopen = v(.keepInputOnReopen, d.keepInputOnReopen)
        historyEnabled = v(.historyEnabled, d.historyEnabled)
        historyLimit = v(.historyLimit, d.historyLimit)
        ocrMergeParagraphs = v(.ocrMergeParagraphs, d.ocrMergeParagraphs)
        ocrLanguages = v(.ocrLanguages, d.ocrLanguages)
        ocrShowHUD = v(.ocrShowHUD, d.ocrShowHUD)
        statusClickOpensInput = v(.statusClickOpensInput, d.statusClickOpensInput)
        onboarded = v(.onboarded, d.onboarded)
        lastWindowOrigin = v(.lastWindowOrigin, d.lastWindowOrigin)
    }
}

@MainActor
public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    @Published public var data: SettingsData {
        didSet { scheduleSave() }
    }

    private let storageURL: URL
    private var saveWork: DispatchWorkItem?

    public init(storageURL: URL = AppPaths.settings) {
        self.storageURL = storageURL
        if let raw = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode(SettingsData.self, from: raw) {
            data = decoded
        } else {
            data = SettingsData()
        }
    }

    public func combo(for action: HotkeyAction) -> KeyCombo? { data.hotkeys[action.rawValue] }

    public func setCombo(_ combo: KeyCombo?, for action: HotkeyAction) {
        data.hotkeys[action.rawValue] = combo
    }

    public var enabledServices: [ServiceConfig] { data.services.filter(\.enabled) }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    public func saveNow() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let raw = try? enc.encode(data) {
            try? FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? raw.write(to: storageURL, options: .atomic)
        }
    }

    public func exportSettings(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(data).write(to: url, options: .atomic)
    }

    public func importSettings(from url: URL) throws {
        data = try JSONDecoder().decode(SettingsData.self, from: Data(contentsOf: url))
    }
}
