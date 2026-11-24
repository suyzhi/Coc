import SwiftUI
import CocCore
import CocServices

/// 单个服务的配置编辑表单。
struct ServiceEditor: View {
    @Binding var config: ServiceConfig
    @ObservedObject var settings = AppSettings.shared
    @State private var showKey = false
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = true
    @State private var editPrompts = false
    @State private var showAdvanced = false
    @State private var testText = "The quick brown fox jumps over the lazy dog."

    private var purposeID: String { PromptPreset.match(config)?.id ?? "custom" }

    var body: some View {
        Form {
            header
            switch config.type {
            case .google:
                note("使用 Google 翻译网页接口，无需 API Key。国内网络可能需要代理（跟随系统代理）。")
            case .apple:
                note("macOS 内置离线翻译（macOS 26+）。首次使用请到「系统设置 → 通用 → 语言与地区 → 翻译语言」下载语言包。")
            case .deepl:
                Section("DeepL API") {
                    keyField
                    TextField("接口地址", text: $config.baseURL, prompt: Text("留空按 Key 类型自动选择"))
                }
            case .openai, .claude:
                connection
                purpose
                advanced
            }
        }
        .formStyle(.grouped)
        .onAppear { editPrompts = purposeID == "custom" }
    }

    // MARK: - 头部：名称、启用、测试

    private var header: some View {
        Section {
            HStack(spacing: 12) {
                ServiceBadge(type: config.type, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    TextField("", text: $config.name, prompt: Text("名称"))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .font(.system(size: 17, weight: .semibold))
                    Text(config.type.title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    runTest()
                } label: {
                    HStack(spacing: 4) {
                        if testing { ProgressView().controlSize(.small) } else { Image(systemName: "bolt.fill") }
                        Text("测试")
                    }
                }
                .disabled(testing)
                Toggle("", isOn: $config.enabled.animation(.snappy)).labelsHidden().toggleStyle(.switch)
            }
            if let testResult {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: testOK ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(testOK ? .green : .red)
                    Text(testResult)
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: testResult)
    }

    private func note(_ text: String) -> some View {
        Section { Text(text).font(.callout).foregroundStyle(.secondary) }
    }

    private var keyField: some View {
        HStack {
            Group {
                if showKey {
                    TextField("API Key", text: $config.apiKey)
                } else {
                    SecureField("API Key", text: $config.apiKey)
                }
            }
            Button { showKey.toggle() } label: { Image(systemName: showKey ? "eye.slash" : "eye") }
                .buttonStyle(.borderless)
        }
    }

    // MARK: - 连接

    private var connection: some View {
        Section("连接") {
            if config.type == .openai {
                Picker("服务商", selection: Binding<String>(
                    get: { ProviderPreset.matching(config)?.id ?? "custom" },
                    set: { id in
                        guard let p = ProviderPreset.ai.first(where: { $0.id == id }), p.type == .openai else { return }
                        // 一次性写回：@Binding 在闭包中读到的是快照，逐字段赋值会互相覆盖
                        var c = config
                        c.applyProvider(p)
                        config = c
                    })) {
                    ForEach(ProviderPreset.ai.filter { $0.type == .openai }) { Text($0.name).tag($0.id) }
                }
                if ProviderPreset.matching(config) == nil {
                    TextField("接口地址", text: $config.baseURL, prompt: Text("https://example.com/v1"))
                }
            }
            keyField
            HStack {
                TextField("模型", text: $config.model)
                let models = ProviderPreset.matching(config)?.models ?? []
                if !models.isEmpty {
                    Menu("") {
                        ForEach(models, id: \.self) { m in Button(m) { config.model = m } }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
        }
    }

    // MARK: - 用途（提示词）

    private var purpose: some View {
        Section {
            Picker("用途", selection: Binding<String>(
                get: { purposeID },
                set: { applyPurpose($0) })) {
                ForEach(PromptPreset.all) { Text($0.title).tag($0.id) }
                Text("自定义").tag("custom")
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if let preset = PromptPreset.match(config) {
                Text(preset.summary).font(.callout).foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            Toggle("仅在点击时请求（窗口中默认折叠，适合解释、润色等）", isOn: $config.manualTrigger)

            DisclosureGroup("编辑提示词", isExpanded: $editPrompts.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 10) {
                    promptEditor("系统提示词", text: $config.systemPrompt, height: 60)
                    promptEditor("用户提示词", text: $config.userPrompt, height: 80)
                    promptEditor("单词 / 短语时使用（留空则同上）", text: $config.wordPrompt, height: 70)
                    Text("变量：{text} 原文 · {from} / {to} 语言英文名 · {from_zh} / {to_zh} 中文名")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 6)
            }
        } header: {
            Text("用途")
        }
        .animation(.snappy, value: purposeID)
    }

    private func applyPurpose(_ id: String) {
        guard let p = PromptPreset.all.first(where: { $0.id == id }) else {
            editPrompts = true
            return
        }
        var c = config
        c.applyPurpose(p)
        config = c
    }

    private var advanced: some View {
        Section {
            DisclosureGroup("高级参数", isExpanded: $showAdvanced.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 10) {
                    if config.type == .claude || ProviderPreset.matching(config) != nil {
                        LabeledContent("接口地址") {
                            TextField("", text: $config.baseURL).multilineTextAlignment(.trailing)
                        }
                    }
                    Toggle("发送 temperature", isOn: $config.sendTemperature)
                    if config.sendTemperature {
                        HStack {
                            Slider(value: $config.temperature, in: 0...1.5, step: 0.05)
                            Text(String(format: "%.2f", config.temperature)).monospacedDigit().frame(width: 38)
                        }
                    }
                    if config.type == .claude {
                        Text("Claude Opus 5 / Sonnet 5 不接受 temperature，建议关闭。").font(.caption).foregroundStyle(.secondary)
                    }
                    LabeledContent("最大输出 tokens") {
                        TextField("", value: $config.maxTokens, format: .number).frame(width: 90)
                    }
                    promptEditor(#"附加请求体 JSON，例如 {"enable_thinking": false}"#, text: $config.extraBody, height: 40, mono: true)
                }
                .padding(.top, 6)
            }
        }
    }

    private func promptEditor(_ title: String, text: Binding<String>, height: CGFloat, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextEditor(text: text)
                .font(.system(size: 12, design: mono ? .monospaced : .default))
                .scrollContentBackground(.hidden)
                // 内容未超出时也会常驻一条空滚动条轨道，隐藏掉（仍可滚动）
                .scrollIndicators(.never)
                .padding(4)
                .frame(minHeight: height)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.1)))
        }
    }

    private func runTest() {
        testing = true
        testResult = nil
        let cfg = config
        let text = testText
        Task { @MainActor in
            let det = LanguageDetector.detect(text)
            let s = AppSettings.shared.data
            let to = Language.resolveTarget(for: det, primary: s.primaryLanguage, secondary: s.secondaryLanguage)
            let req = TranslateRequest(text: text, from: .auto, detected: det, to: to, isWord: TextProcessor.isWordLike(text))
            let start = Date()
            do {
                let out = try await TranslatorHub.translate(cfg, req)
                testOK = true
                testResult = String(format: "%.1f 秒 · ", Date().timeIntervalSince(start)) + out
            } catch {
                testOK = false
                testResult = error.localizedDescription
            }
            testing = false
        }
    }
}
