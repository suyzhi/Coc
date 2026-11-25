import SwiftUI
import CocCore

struct ShortcutSettings: View {
    private let windowShortcuts: [(key: String, desc: String)] = [
        ("回车 / ⇧回车", "翻译 / 换行"),
        ("Esc", "关闭窗口"),
        ("⌘P", "钉住窗口"),
        ("⌘S", "收藏结果"),
        ("⌘R", "重新翻译"),
        ("⌘K", "清空输入"),
        ("⌘[ / ⌘]", "切换服务标签"),
        ("⌘\\", "聚焦 / 分栏对比"),
        ("⌘1 … ⌘9", "复制第 N 个结果"),
        ("⌘⇧C", "复制当前标签结果"),
        ("⌘Y", "历史记录与收藏"),
        ("⌘,", "偏好设置"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPageHeader("快捷键", subtitle: "自定义全局呼出热键，随时随地一键划词、截图与翻译")

                SettingsCard(
                    title: "全局快捷键",
                    footer: "点击录制胶囊后按下组合键即可生效；按 Esc 取消录制，按 ⌫ 清除当前绑定。"
                ) {
                    let actions = Array(HotkeyAction.allCases.enumerated())
                    ForEach(actions, id: \.element.id) { index, action in
                        SettingsRow(
                            icon: action.symbol,
                            iconTint: tint(for: action),
                            title: action.title,
                            detail: action.detail
                        ) {
                            ShortcutRecorder(action: action)
                        }
                        if index < actions.count - 1 {
                            SettingsRowDivider()
                        }
                    }
                }

                SettingsCard(title: "翻译窗口内快捷键") {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 16),
                            GridItem(.flexible(), spacing: 16),
                        ],
                        spacing: 10
                    ) {
                        ForEach(windowShortcuts, id: \.key) { item in
                            HStack(spacing: 8) {
                                Text(item.desc)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.primary.opacity(0.86))
                                Spacer(minLength: 4)
                                GlassKeycap(text: item.key)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.035))
                            )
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
    }

    private func tint(for action: HotkeyAction) -> Color {
        switch action {
        case .selection: return Color(red: 0.28, green: 0.54, blue: 0.98)
        case .input: return Color(red: 0.54, green: 0.36, blue: 0.96)
        case .screenshot: return Color(red: 0.95, green: 0.52, blue: 0.20)
        case .clipboard: return Color(red: 0.20, green: 0.72, blue: 0.56)
        case .ocr: return Color(red: 0.88, green: 0.36, blue: 0.58)
        case .replace: return Color(red: 0.22, green: 0.68, blue: 0.88)
        }
    }
}
