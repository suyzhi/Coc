import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CocCore
import CocSystem

/// 高级设置（文本处理、OCR、历史、配置、关于）。
struct AdvancedSettings: View {
    @ObservedObject var s = AppSettings.shared
    @ObservedObject var history = HistoryStore.shared
    @State private var confirmClear = false
    @State private var message: String?
    var onOpenHistory: () -> Void
    var onOpenWelcome: () -> Void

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
                    Button("查看…") { onOpenHistory() }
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
                Button("重新显示欢迎引导") { onOpenWelcome() }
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
