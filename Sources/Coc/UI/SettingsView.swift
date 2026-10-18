import SwiftUI
import Combine
import ServiceManagement
import UniformTypeIdentifiers

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, shortcuts, services, advanced
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: return "通用"
        case .shortcuts: return "快捷键"
        case .services: return "服务"
        case .advanced: return "高级"
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .shortcuts: return "command"
        case .services: return "sparkles"
        case .advanced: return "slider.horizontal.3"
        }
    }
    /// 每个标签页的固定尺寸，切换时窗口以动画过渡
    var size: CGSize {
        switch self {
        case .general: return CGSize(width: 560, height: 600)
        case .shortcuts: return CGSize(width: 560, height: 560)
        case .services: return CGSize(width: 780, height: 600)
        case .advanced: return CGSize(width: 560, height: 620)
        }
    }

    @MainActor @ViewBuilder
    var view: some View {
        switch self {
        case .general: GeneralSettings()
        case .shortcuts: ShortcutSettings()
        case .services: ServiceSettings()
        case .advanced: AdvancedSettings()
        }
    }
}

/// 系统偏好设置风格的窗口：顶部工具栏图标切换，切换时窗口尺寸平滑过渡。
@MainActor
final class SettingsTabController: NSTabViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        // 不用系统 crossfade：它按旧尺寸截取旧页面快照，窗口尺寸变化时快照错位、与新页面叠在一起
        transitionOptions = [.allowUserInteraction]
        canPropagateSelectedChildViewControllerTitle = false
        for tab in SettingsTab.allCases {
            let host = NSHostingController(rootView: tab.view.frame(width: tab.size.width, height: tab.size.height))
            host.preferredContentSize = tab.size
            let item = NSTabViewItem(viewController: host)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
            item.identifier = tab.rawValue
            addTabViewItem(item)
        }
    }

    func select(_ tab: SettingsTab) {
        if let idx = SettingsTab.allCases.firstIndex(of: tab) { selectedTabViewItemIndex = idx }
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let item = tabViewItem, let window = view.window,
              let tab = SettingsTab(rawValue: item.identifier as? String ?? "") else { return }
        window.title = tab.title
        // 窗口尺寸由 NSTabViewController 按 preferredContentSize 自动调整；
        // 再叠加自定义的窗口帧动画会与之冲突，过渡中出现错位的工具栏背景和分隔线
        guard window.isVisible, let content = item.view else { return }
        content.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            content.animator().alphaValue = 1
        }
    }
}

// MARK: - 权限提示横幅

struct PermissionBanner: View {
    @State private var ax = Permissions.accessibilityGranted
    @State private var screen = Permissions.screenRecordingGranted
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if !ax || !screen {
                VStack(alignment: .leading, spacing: 10) {
                    Label("还有权限未生效", systemImage: "lock.shield.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    if !ax {
                        PermissionRow(title: "辅助功能", detail: "划词翻译、划词替换需要", accessibility: true)
                    }
                    if !screen {
                        PermissionRow(title: "屏幕录制", detail: "截图翻译、截图 OCR 需要", accessibility: false)
                    }
                    Text("如果系统设置里已经打开了 Coc 却仍显示未生效：说明那是旧版本留下的授权记录。点「重置授权」清除后，在弹出的系统设置里重新打开即可。屏幕录制开启后需重启 Coc。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.25)))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: ax)
        .animation(.snappy, value: screen)
        .onReceive(timer) { _ in
            ax = Permissions.accessibilityGranted
            screen = Permissions.screenRecordingGranted
        }
    }
}

/// 一项权限的操作行：去开启 / 重置授权 / （屏幕录制）重启生效。
struct PermissionRow: View {
    let title: String
    let detail: String
    let accessibility: Bool

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("去开启") {
                if accessibility {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                } else {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
            }
            Button("重置授权") { Permissions.resetAndRequest(accessibility: accessibility) }
                .help("清除系统里失效的旧授权记录，然后重新授权")
            if !accessibility {
                Button("重启生效") { Permissions.relaunch() }
                    .help("开启屏幕录制后需要重启 Coc")
            }
        }
        .controlSize(.small)
    }
}

// MARK: - 通用

struct GeneralSettings: View {
    @ObservedObject var s = AppSettings.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            PermissionBanner()
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            Section {
                Toggle("登录时自动启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                Toggle("左键点击菜单栏图标直接打开输入翻译（右键显示菜单）", isOn: $s.data.statusClickOpensInput)
            }
            Section {
                Picker("首选语言", selection: $s.data.primaryLanguage) {
                    ForEach(Language.concrete) { Text($0.displayName).tag($0) }
                }
                Picker("次选语言", selection: $s.data.secondaryLanguage) {
                    ForEach(Language.concrete) { Text($0.displayName).tag($0) }
                }
            } header: {
                Text("语言")
            } footer: {
                Text("原文是首选语言时译为次选语言，否则译为首选语言。").font(.caption).foregroundStyle(.secondary)
            }
            Section("翻译窗口") {
                Picker("划词 / 截图时", selection: $s.data.windowPosition) {
                    ForEach(WindowPosition.allCases) { Text($0.title).tag($0) }
                }
                Picker("输入翻译时", selection: $s.data.inputWindowPosition) {
                    ForEach(WindowPosition.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("宽度") {
                    HStack {
                        Slider(value: $s.data.windowWidth, in: 320...900, step: 10)
                        Text("\(Int(s.data.windowWidth))").monospacedDigit().frame(width: 36)
                    }
                }
                LabeledContent("最大高度") {
                    HStack {
                        Slider(value: $s.data.maxWindowHeight, in: 300...1200, step: 20)
                        Text("\(Int(s.data.maxWindowHeight))").monospacedDigit().frame(width: 36)
                    }
                }
                LabeledContent("字号") {
                    Stepper("\(Int(s.data.fontSize)) pt", value: $s.data.fontSize, in: 11...24)
                }
                Toggle("失去焦点时自动关闭（钉住的窗口除外）", isOn: $s.data.closeOnDeactivate)
                Toggle("翻译完成后自动复制第一个结果", isOn: $s.data.autoCopyFirstResult)
                Toggle("输入翻译时保留上次的内容", isOn: $s.data.keepInputOnReopen)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - 快捷键

struct ShortcutSettings: View {
    var body: some View {
        Form {
            Section {
                ForEach(HotkeyAction.allCases) { action in
                    LabeledContent {
                        ShortcutRecorder(action: action)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: action.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor.gradient))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(action.title)
                                Text(action.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("全局快捷键")
            } footer: {
                Text("点击后按下组合键即可录制；Esc 取消，⌫ 清除。").font(.caption).foregroundStyle(.secondary)
            }
            Section("翻译窗口内") {
                shortcutRow("回车 / ⇧回车", "翻译 / 换行")
                shortcutRow("Esc", "关闭窗口")
                shortcutRow("⌘P", "钉住窗口")
                shortcutRow("⌘R", "重新翻译")
                shortcutRow("⌘S", "收藏")
                shortcutRow("⌘K", "清空输入")
                shortcutRow("⌘1 … ⌘9", "复制第 N 个结果")
                shortcutRow("⌘Y / ⌘,", "历史记录 / 偏好设置")
            }
        }
        .formStyle(.grouped)
    }

    private func shortcutRow(_ key: String, _ desc: String) -> some View {
        LabeledContent(desc) {
            Text(key)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.07)))
        }
    }
}

// MARK: - 高级（文本处理、OCR、历史、配置、关于）

struct AdvancedSettings: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var history = HistoryStore.shared
    @State private var confirmClear = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                Toggle("取词失败时通过「拷贝」获取选中文本（菜单拷贝 / 模拟 ⌘C，自动恢复剪贴板）", isOn: $s.data.useCopyFallback)
                Toggle("去除首尾空白", isOn: $s.data.trimWhitespace)
                Toggle("拆分代码标识符（getUserName → get user name）", isOn: $s.data.splitIdentifiers)
                Toggle("合并段落内的换行（PDF 复制的文本）", isOn: $s.data.mergeLineBreaks)
            } header: {
                Text("取词与文本处理")
            }
            Section("截图 OCR") {
                Toggle("将同一段落的多行合并", isOn: $s.data.ocrMergeParagraphs)
                Toggle("静默 OCR 完成后显示提示", isOn: $s.data.ocrShowHUD)
                LabeledContent("优先识别") {
                    let langs = Language.concrete.filter { $0.visionCode != nil }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), alignment: .leading), count: 3), spacing: 4) {
                        ForEach(langs) { lang in
                            Toggle(lang.displayName, isOn: Binding(
                                get: { s.data.ocrLanguages.contains(lang) },
                                set: { on in
                                    if on { s.data.ocrLanguages.append(lang) } else { s.data.ocrLanguages.removeAll { $0 == lang } }
                                }))
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
            Section("历史记录") {
                Toggle("保存翻译历史", isOn: $s.data.historyEnabled)
                Picker("最多保留", selection: $s.data.historyLimit) {
                    ForEach([200, 500, 1000, 3000, 10000], id: \.self) { Text("\($0) 条").tag($0) }
                }
                HStack {
                    Text("\(history.items.count) 条，收藏 \(history.items.filter(\.favorite).count) 条").foregroundStyle(.secondary)
                    Spacer()
                    Button("查看…") { AppDelegate.shared?.openHistory() }
                    Button("清空", role: .destructive) { confirmClear = true }
                }
            }
            Section {
                HStack {
                    Button("导出配置…") { exportSettings() }
                    Button("导入配置…") { importSettings() }
                    Spacer()
                    Button("数据目录") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.settings]) }
                }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            } header: {
                Text("配置")
            } footer: {
                Text("导出的配置包含 API Key，请妥善保管。").font(.caption).foregroundStyle(.secondary)
            }
            Section("关于") {
                LabeledContent("Coc 翻译", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                Button("重新显示欢迎引导") { AppDelegate.shared?.openWelcome() }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("确定清空历史记录吗？收藏的条目会保留。", isPresented: $confirmClear) {
            Button("清空", role: .destructive) { history.clear(keepFavorites: true) }
        }
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Coc-settings.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try s.exportSettings(to: url); message = "已导出到 \(url.path)" } catch { message = error.localizedDescription }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try s.importSettings(from: url)
            HotkeyManager.shared.reload()
            message = "导入成功"
        } catch { message = "导入失败：\(error.localizedDescription)" }
    }
}
