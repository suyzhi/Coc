import SwiftUI
import ServiceManagement
import CocCore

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
