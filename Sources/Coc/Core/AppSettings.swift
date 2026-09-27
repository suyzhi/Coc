import Foundation
import Combine

enum WindowPosition: String, Codable, CaseIterable, Identifiable {
    case mouse, center, last
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mouse: return "跟随鼠标"
        case .center: return "屏幕中上方"
        case .last: return "上次关闭的位置"
        }
    }
}

enum AppPaths {
    static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Coc", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    static let settings = supportDir.appendingPathComponent("settings.json")
    static let history = supportDir.appendingPathComponent("history.json")
}

/// 所有可持久化的设置。字段均给默认值，旧版本配置缺字段时也能正常解码。
struct SettingsData: Codable {
    var services: [ServiceConfig] = [
        .makeDefault(.google),
        .makeDefault(.apple),
        { var s = ServiceConfig.makeDefault(.openai); s.enabled = false; return s }(),
    ]
    var hotkeys: [String: KeyCombo] = Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { a in a.defaultCombo.map { (a.rawValue, $0) } })
    var primaryLanguage: Language = .zhHans
    var secondaryLanguage: Language = .en
    var windowPosition: WindowPosition = .mouse
    var inputWindowPosition: WindowPosition = .center
    var windowWidth: Double = 460
    var maxWindowHeight: Double = 680
    var fontSize: Double = 14
    var autoCopyFirstResult = false
    var closeOnDeactivate = true
    var mergeLineBreaks = false
    var splitIdentifiers = true
    var trimWhitespace = true
    var useCopyFallback = true
    var showSourceWhenSelecting = true
    var keepInputOnReopen = false
    var historyEnabled = true
    var historyLimit = 1000
    var ocrMergeParagraphs = true
    var ocrLanguages: [Language] = [.zhHans, .en, .ja]
    var ocrShowHUD = true
    var statusClickOpensInput = true
    var onboarded = false
    var lastWindowOrigin: [Double]? = nil

    init() {}

    init(from decoder: Decoder) throws {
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
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var data: SettingsData {
        didSet { scheduleSave() }
    }

    private var saveWork: DispatchWorkItem?

    private init() {
        if let raw = try? Data(contentsOf: AppPaths.settings),
           let decoded = try? JSONDecoder().decode(SettingsData.self, from: raw) {
            data = decoded
        } else {
            data = SettingsData()
        }
    }

    func combo(for action: HotkeyAction) -> KeyCombo? { data.hotkeys[action.rawValue] }

    func setCombo(_ combo: KeyCombo?, for action: HotkeyAction) {
        data.hotkeys[action.rawValue] = combo
    }

    var enabledServices: [ServiceConfig] { data.services.filter(\.enabled) }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let raw = try? enc.encode(data) {
            try? raw.write(to: AppPaths.settings, options: .atomic)
        }
    }

    func exportSettings(to url: URL) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(data).write(to: url, options: .atomic)
    }

    func importSettings(from url: URL) throws {
        data = try JSONDecoder().decode(SettingsData.self, from: Data(contentsOf: url))
    }
}
