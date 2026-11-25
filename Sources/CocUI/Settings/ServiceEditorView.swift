import SwiftUI
import CocCore
import CocServices

/// 单个服务的配置编辑面板（卡片化设计，支持连通性测试与提示词预设）。
struct ServiceEditor: View {
    @Binding var config: ServiceConfig
    @ObservedObject var settings = AppSettings.shared
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = true
    @State private var editPrompts = false
    @State private var showAdvanced = false
    @State private var testText = "The quick brown fox jumps over the lazy dog."

    private var purposeID: String { PromptPreset.match(config)?.id ?? "custom" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard

                switch config.type {
                case .google:
                    infoCard(
                        icon: "globe",
                        tint: .blue,
                        text: "使用 Google 翻译网页接口，无需 API Key。若当前网络环境无法直连，将自动跟随系统代理。"
                    )
                case .apple:
                    infoCard(
                        icon: "apple.logo",
                        tint: .gray,
                        text: "macOS 内置离线翻译（macOS 26+）。首次使用请前往「系统设置 → 通用 → 语言与地区 → 翻译语言」下载所需语言包。"
                    )
                case .deepl:
                    SettingsCard(title: "DeepL API") {
                        SettingsRow(title: "API Key") {
                            APIKeyField(apiKey: $config.apiKey)
                                .frame(maxWidth: 260)
                        }
                        SettingsRowDivider()
                        SettingsRow(title: "接口地址", detail: "留空时自动识别 Free / Pro Key") {
                            TextField("", text: $config.baseURL, prompt: Text("自动选择"))
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 240)
                        }
                    }
                case .openai, .claude:
                    connectionCard
                    purposeCard
                    advancedCard
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 26)
        }
        .scrollIndicators(.automatic)
        .onAppear { editPrompts = purposeID == "custom" }
    }

    // MARK: - 头部：名称、启用、连通测试

    private var headerCard: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ServiceBadge(type: config.type, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        TextField("", text: $config.name, prompt: Text("服务名称"))
                            .labelsHidden()
                            .textFieldStyle(.plain)
                            .font(.system(size: 17, weight: .bold))
                        Text(config.type.title)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button {
                        runTest()
                    } label: {
                        HStack(spacing: 5) {
                            if testing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 10.5, weight: .bold))
                            }
                            Text(testing ? "测试中" : "测试")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassCapsule(tint: Color.accentColor.opacity(0.18), prominent: true)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(testing)

                    Toggle("", isOn: $config.enabled.animation(.snappy))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                if let testResult {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: testOK ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(testOK ? .green : .red)
                            .padding(.top, 1)
                        Text(testResult)
                            .font(.system(size: 12))
                            .foregroundStyle(.primary.opacity(0.9))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill((testOK ? Color.green : Color.red).opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder((testOK ? Color.green : Color.red).opacity(0.24), lineWidth: 0.7)
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(14)
        }
        .animation(.snappy, value: testResult)
    }

    private func infoCard(icon: String, tint: Color, text: String) -> some View {
        SettingsCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.gradient))
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    // MARK: - 连接配置

    private var connectionCard: some View {
        SettingsCard(title: "连接配置") {
            if config.type == .openai {
                SettingsRow(title: "服务商预设") {
                    Picker("", selection: Binding<String>(
                        get: { ProviderPreset.matching(config)?.id ?? "custom" },
                        set: { id in
                            guard let p = ProviderPreset.ai.first(where: { $0.id == id }), p.type == .openai else { return }
                            var c = config
                            c.applyProvider(p)
                            config = c
                        })) {
                        ForEach(ProviderPreset.ai.filter { $0.type == .openai }) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
                SettingsRowDivider()
                if ProviderPreset.matching(config) == nil {
                    SettingsRow(title: "接口地址") {
                        TextField("", text: $config.baseURL, prompt: Text("https://example.com/v1"))
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 250)
                    }
                    SettingsRowDivider()
                }
            }

            SettingsRow(title: "API Key") {
                APIKeyField(apiKey: $config.apiKey)
                    .frame(maxWidth: 250)
            }
            SettingsRowDivider()
            SettingsRow(title: "模型名称") {
                HStack(spacing: 6) {
                    TextField("", text: $config.model, prompt: Text("输入模型 ID"))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 215)
                    let models = ProviderPreset.matching(config)?.models ?? []
                    if !models.isEmpty {
                        Menu {
                            ForEach(models, id: \.self) { m in Button(m) { config.model = m } }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 22)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("选择常用模型")
                    }
                }
            }
        }
    }

    // MARK: - AI 用途与提示词

    private var purposeCard: some View {
        SettingsCard(title: "AI 用途与提示词") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("用途", selection: Binding<String>(
                    get: { purposeID },
                    set: { applyPurpose($0) })) {
                    ForEach(PromptPreset.all) { Text($0.title).tag($0.id) }
                    Text("自定义").tag("custom")
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if let preset = PromptPreset.match(config) {
                    Text(preset.summary)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .animation(.snappy, value: purposeID)

            SettingsRowDivider()

            SettingsRow(
                title: "仅点击标签时请求",
                detail: "不在默认翻译时自动消耗 Token，适合解释、润色等按需服务"
            ) {
                Toggle("", isOn: $config.manualTrigger)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            SettingsRowDivider()

            DisclosureGroup(isExpanded: $editPrompts.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 10) {
                    PromptTextArea(title: "系统提示词", text: $config.systemPrompt, height: 64)
                    PromptTextArea(title: "用户提示词", text: $config.userPrompt, height: 84)
                    PromptTextArea(title: "单词 / 短语专用提示词（留空则沿用上方）", text: $config.wordPrompt, height: 72)

                    HStack(spacing: 5) {
                        Text("可用变量")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        ForEach(["{text}", "{from}", "{to}", "{from_zh}", "{to_zh}"], id: \.self) { token in
                            Text(token)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))
                        }
                    }
                }
                .padding(.top, 10)
            } label: {
                Text("自定义提示词")
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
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

    // MARK: - 高级参数

    private var advancedCard: some View {
        SettingsCard {
            DisclosureGroup(isExpanded: $showAdvanced.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 12) {
                    if config.type == .claude || ProviderPreset.matching(config) != nil {
                        HStack {
                            Text("接口地址").font(.system(size: 12.5))
                            Spacer()
                            TextField("", text: $config.baseURL)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 250)
                        }
                    }

                    HStack {
                        Text("发送 temperature").font(.system(size: 12.5))
                        Spacer()
                        Toggle("", isOn: $config.sendTemperature)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    if config.sendTemperature {
                        HStack(spacing: 10) {
                            Slider(value: $config.temperature, in: 0...1.5, step: 0.05)
                            SettingsValueBadge(text: String(format: "%.2f", config.temperature))
                        }
                    }

                    if config.type == .claude {
                        Text("Claude Opus 5 / Sonnet 5 不接受 temperature 参数，建议保持关闭。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("最大输出 tokens").font(.system(size: 12.5))
                        Spacer()
                        TextField("", value: $config.maxTokens, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 96)
                    }

                    PromptTextArea(
                        title: #"附加请求体 JSON，例如 {"enable_thinking": false}"#,
                        text: $config.extraBody,
                        height: 44,
                        monospaced: true
                    )
                }
                .padding(.top, 10)
            } label: {
                Text("高级请求参数")
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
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
