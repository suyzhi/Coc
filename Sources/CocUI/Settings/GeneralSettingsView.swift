import SwiftUI
import CocCore
import CocSystem

struct GeneralSettings: View {
    @ObservedObject var s = AppSettings.shared
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPageHeader("通用", subtitle: "配置启动行为、默认互译语言与主翻译浮窗体验")

                PermissionBanner()

                SettingsCard(title: "启动与菜单栏") {
                    SettingsRow(
                        icon: "power",
                        iconTint: .green,
                        title: "登录时自动启动",
                        detail: "开机后静默常驻菜单栏，随时呼出翻译"
                    ) {
                        Toggle("", isOn: $launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: launchAtLogin) { _, on in
                                do {
                                    try LaunchAtLogin.setEnabled(on)
                                    loginError = nil
                                } catch {
                                    loginError = error.localizedDescription
                                    launchAtLogin = LaunchAtLogin.isEnabled
                                }
                            }
                    }
                    if let loginError {
                        Text(loginError)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                    }
                    SettingsRowDivider()
                    SettingsRow(
                        icon: "menubar.rectangle",
                        iconTint: .blue,
                        title: "左键点击菜单栏图标打开输入翻译",
                        detail: "右键点击或按住 ⌥/⌃ 显示完整菜单"
                    ) {
                        Toggle("", isOn: $s.data.statusClickOpensInput)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }

                SettingsCard(
                    title: "自动互译语言",
                    footer: "目标语言设为「自动」时：原文为首选语言则译为次选语言，否则译为首选语言。"
                ) {
                    SettingsRow(
                        icon: "character.book.closed.fill",
                        iconTint: .indigo,
                        title: "首选语言"
                    ) {
                        Picker("", selection: $s.data.primaryLanguage) {
                            ForEach(Language.concrete) { Text($0.displayName).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                    SettingsRowDivider()
                    SettingsRow(
                        icon: "globe",
                        iconTint: .teal,
                        title: "次选语言"
                    ) {
                        Picker("", selection: $s.data.secondaryLanguage) {
                            ForEach(Language.concrete) { Text($0.displayName).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                }

                SettingsCard(title: "翻译浮窗") {
                    SettingsRow(title: "默认视图布局", detail: "也可在浮窗内按 ⌘\\ 随时切换") {
                        Picker("", selection: $s.data.splitCompareMode) {
                            Text("单栏聚焦").tag(false)
                            Text("分栏对比").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "划词 / 截图弹出位置") {
                        Picker("", selection: $s.data.windowPosition) {
                            ForEach(WindowPosition.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "输入翻译弹出位置") {
                        Picker("", selection: $s.data.inputWindowPosition) {
                            ForEach(WindowPosition.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "浮窗宽度") {
                        HStack(spacing: 10) {
                            Slider(value: $s.data.windowWidth, in: 380...900, step: 10)
                                .frame(width: 160)
                            SettingsValueBadge(text: "\(Int(s.data.windowWidth)) px")
                        }
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "最大高度") {
                        HStack(spacing: 10) {
                            Slider(value: $s.data.maxWindowHeight, in: 300...1200, step: 20)
                                .frame(width: 160)
                            SettingsValueBadge(text: "\(Int(s.data.maxWindowHeight)) px")
                        }
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "译文字号") {
                        HStack(spacing: 10) {
                            SettingsValueBadge(text: "\(Int(s.data.fontSize)) pt")
                            Stepper("", value: $s.data.fontSize, in: 11...24)
                                .labelsHidden()
                        }
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "失去焦点时自动关闭", detail: "点击外部区域收起浮窗（钉住的窗口除外）") {
                        Toggle("", isOn: $s.data.closeOnDeactivate)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "翻译完成后自动复制第一个结果") {
                        Toggle("", isOn: $s.data.autoCopyFirstResult)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRowDivider()
                    SettingsRow(title: "重新打开输入翻译时保留上次内容") {
                        Toggle("", isOn: $s.data.keepInputOnReopen)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.automatic)
    }
}
