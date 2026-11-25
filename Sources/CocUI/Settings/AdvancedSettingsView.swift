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

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPageHeader("高级", subtitle: "文本预处理、截图 OCR 语言偏好与本地数据管理")

                SettingsCard(title: "取词与文本处理") {
                    SettingsRow(
                        title: "取词失败时通过「拷贝」兜底",
                        detail: "自动尝试菜单拷贝或模拟 ⌘C 获取选中文本，读取后立即恢复剪贴板"
                    ) {
                        Toggle("", isOn: $s.data.useCopyFallback)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "去除首尾空白") {
                        Toggle("", isOn: $s.data.trimWhitespace)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "拆分代码标识符", detail: "例如 getUserName → get user name") {
                        Toggle("", isOn: $s.data.splitIdentifiers)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "合并段落内的硬换行", detail: "适合从 PDF 复制出来的断行文本") {
                        Toggle("", isOn: $s.data.mergeLineBreaks)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }

                SettingsCard(title: "截图 OCR") {
                    SettingsRow(title: "将同一段落的多行合并") {
                        Toggle("", isOn: $s.data.ocrMergeParagraphs)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "静默 OCR 完成后显示提示") {
                        Toggle("", isOn: $s.data.ocrShowHUD)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("优先识别语言")
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text("已选 \(s.data.ocrLanguages.count) 种")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        let langs = Language.concrete.filter { $0.visionCode != nil }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 7)], spacing: 7) {
                            ForEach(langs) { lang in
                                let active = s.data.ocrLanguages.contains(lang)
                                Button {
                                    withAnimation(.snappy) {
                                        if active {
                                            s.data.ocrLanguages.removeAll { $0 == lang }
                                        } else {
                                            s.data.ocrLanguages.append(lang)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        if active {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9.5, weight: .bold))
                                        }
                                        Text(lang.displayName)
                                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(active ? Color.accentColor : Color.primary.opacity(0.75))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .padding(.horizontal, 8)
                                    .background(
                                        Capsule().fill(active ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            active ? Color.accentColor.opacity(0.42) : Color.primary.opacity(0.08),
                                            lineWidth: 0.75
                                        )
                                    )
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    }
                    .padding(14)
                }

                SettingsCard(title: "历史记录") {
                    SettingsRow(title: "保存翻译历史") {
                        Toggle("", isOn: $s.data.historyEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "最多保留条数") {
                        Picker("", selection: $s.data.historyLimit) {
                            ForEach([200, 500, 1000, 3000, 10000], id: \.self) { Text("\($0) 条").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 110)
                    }
                    SettingsRowDivider()
                    SettingsRow(
                        title: "当前存储",
                        detail: "共 \(history.items.count) 条记录，其中收藏 \(history.items.filter(\.favorite).count) 条"
                    ) {
                        HStack(spacing: 8) {
                            SettingsPillButton(title: "查看", symbol: "clock.arrow.circlepath") {
                                onOpenHistory()
                            }
                            SettingsPillButton(title: "清空", symbol: "trash", destructive: true) {
                                confirmClear = true
                            }
                        }
                    }
                }

                SettingsCard(
                    title: "配置与数据",
                    footer: "导出的配置文件包含 API Key，请妥善保管。"
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            SettingsPillButton(title: "导出配置…", symbol: "square.and.arrow.up") {
                                exportSettings()
                            }
                            SettingsPillButton(title: "导入配置…", symbol: "square.and.arrow.down") {
                                importSettings()
                            }
                            Spacer()
                            SettingsPillButton(title: "在访达中显示", symbol: "folder") {
                                NSWorkspace.shared.activateFileViewerSelecting([AppPaths.settings])
                            }
                        }
                        if let message {
                            Text(message)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                }

                SettingsCard(title: "关于") {
                    HStack(spacing: 12) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Coc 翻译")
                                .font(.system(size: 14, weight: .bold))
                            Text("版本 \(appVersion) · 原生 SwiftUI / AppKit")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        SettingsPillButton(title: "查看欢迎引导", symbol: "sparkles") {
                            onOpenWelcome()
                        }
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.automatic)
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
