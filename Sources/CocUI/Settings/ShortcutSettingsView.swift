import SwiftUI
import CocCore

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
