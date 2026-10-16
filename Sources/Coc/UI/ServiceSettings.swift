import SwiftUI

struct ProviderPreset: Identifiable {
    let id: String
    let name: String
    let type: ServiceType
    let baseURL: String
    let model: String
    var models: [String] = []

    static let ai: [ProviderPreset] = [
        .init(id: "deepseek", name: "DeepSeek", type: .openai, baseURL: "https://api.deepseek.com", model: "deepseek-chat",
              models: ["deepseek-chat", "deepseek-reasoner"]),
        .init(id: "claude", name: "Claude", type: .claude, baseURL: "https://api.anthropic.com", model: "claude-opus-5",
              models: ["claude-opus-5", "claude-sonnet-5", "claude-haiku-4-5"]),
        .init(id: "openai", name: "OpenAI", type: .openai, baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini",
              models: ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"]),
        .init(id: "kimi", name: "Kimi", type: .openai, baseURL: "https://api.moonshot.cn/v1", model: "moonshot-v1-8k"),
        .init(id: "qwen", name: "通义千问", type: .openai, baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1", model: "qwen-plus",
              models: ["qwen-plus", "qwen-turbo", "qwen-max"]),
        .init(id: "zhipu", name: "智谱 GLM", type: .openai, baseURL: "https://open.bigmodel.cn/api/paas/v4", model: "glm-4-flash"),
        .init(id: "siliconflow", name: "硅基流动", type: .openai, baseURL: "https://api.siliconflow.cn/v1", model: "deepseek-ai/DeepSeek-V3"),
        .init(id: "openrouter", name: "OpenRouter", type: .openai, baseURL: "https://openrouter.ai/api/v1", model: "openai/gpt-4o-mini"),
        .init(id: "gemini", name: "Gemini", type: .openai, baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", model: "gemini-2.0-flash"),
        .init(id: "ollama", name: "Ollama（本地）", type: .openai, baseURL: "http://localhost:11434/v1", model: "qwen2.5:7b"),
        .init(id: "lmstudio", name: "LM Studio（本地）", type: .openai, baseURL: "http://localhost:1234/v1", model: ""),
        .init(id: "custom", name: "自定义 OpenAI 兼容接口", type: .openai, baseURL: "", model: ""),
    ]

    static func matching(_ cfg: ServiceConfig) -> ProviderPreset? {
        let base = cfg.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return ai.first { $0.type == cfg.type && !$0.baseURL.isEmpty && $0.baseURL == base }
            ?? (cfg.type == .claude ? ai.first { $0.id == "claude" } : nil)
    }
}

struct ServiceSettings: View {
    @ObservedObject var s = AppSettings.shared
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 230)
            Divider()
            Group {
                if let id = selection, let idx = s.data.services.firstIndex(where: { $0.id == id }) {
                    ServiceEditor(config: $s.data.services[idx])
                        .id(id)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(.tertiary)
                        Text("选择左侧的服务进行编辑").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.15), value: selection)
        }
        .onAppear {
            // 调试：COC_SERVICE_INDEX=n 直接选中第 n 个服务
            if let i = ProcessInfo.processInfo.environment["COC_SERVICE_INDEX"].flatMap(Int.init), s.data.services.indices.contains(i) {
                selection = s.data.services[i].id
            }
            if selection == nil { selection = s.data.services.first?.id }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach($s.data.services) { $svc in
                    HStack(spacing: 9) {
                        ServiceBadge(type: svc.type, size: 24)
                            .opacity(svc.enabled ? 1 : 0.4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(svc.name).lineLimit(1)
                            Text(subtitle(svc)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Toggle("", isOn: $svc.enabled.animation(.snappy))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                    .tag(svc.id)
                    .padding(.vertical, 3)
                    .contextMenu {
                        Button("复制一份") { duplicate(svc.id) }
                        Button("删除", role: .destructive) { remove(svc.id) }
                    }
                }
                .onMove { s.data.services.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.sidebar)
            .animation(.snappy, value: s.data.services.map(\.id))

            Divider()
            HStack(spacing: 6) {
                Menu {
                    Section("AI 服务") {
                        ForEach(ProviderPreset.ai) { p in Button(p.name) { add(p) } }
                    }
                    Section("翻译服务") {
                        ForEach([ServiceType.google, .apple, .deepl]) { t in Button(t.title) { add(t) } }
                    }
                } label: {
                    Label("添加", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                Text("拖动排序").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
    }

    private func subtitle(_ svc: ServiceConfig) -> String {
        guard svc.type.isAI else { return svc.type.title }
        let purpose = PromptPreset.match(svc)?.title ?? "自定义提示词"
        return svc.manualTrigger ? "\(purpose) · 点击时请求" : purpose
    }

    private func add(_ provider: ProviderPreset) {
        var cfg = ServiceConfig.makeDefault(provider.type)
        cfg.name = provider.id == "custom" ? "AI 服务" : provider.name
        cfg.baseURL = provider.baseURL
        cfg.model = provider.model
        // 同一服务商已填过 Key 时直接复用
        if let existing = s.data.services.first(where: { $0.type == provider.type && $0.baseURL == provider.baseURL && !$0.apiKey.isEmpty }) {
            cfg.apiKey = existing.apiKey
        }
        append(cfg)
    }

    private func add(_ t: ServiceType) { append(.makeDefault(t)) }

    private func append(_ cfg: ServiceConfig) {
        withAnimation(.snappy) { s.data.services.append(cfg) }
        selection = cfg.id
    }

    private func remove(_ id: UUID) {
        guard let idx = s.data.services.firstIndex(where: { $0.id == id }) else { return }
        _ = withAnimation(.snappy) { s.data.services.remove(at: idx) }
        if selection == id {
            selection = s.data.services.indices.contains(idx) ? s.data.services[idx].id : s.data.services.last?.id
        }
    }

    private func duplicate(_ id: UUID) {
        guard let idx = s.data.services.firstIndex(where: { $0.id == id }) else { return }
        var copy = s.data.services[idx]
        copy.id = UUID()
        copy.name += " 副本"
        withAnimation(.snappy) { s.data.services.insert(copy, at: idx + 1) }
        selection = copy.id
    }
}

extension PromptPreset {
    static func match(_ cfg: ServiceConfig) -> PromptPreset? {
        all.first { $0.system == cfg.systemPrompt && $0.user == cfg.userPrompt }
    }

    var summary: String {
        switch id {
        case "translate": return "忠实翻译原文；选中单个单词时自动给出词典式释义。"
        case "dictionary": return "给出音标、释义、例句和常见搭配，适合查词。"
        case "explain": return "用通俗语言解释概念、术语、句子或代码。"
        case "polish": return "润色原文，使其更地道、流畅（保持原语言）。"
        case "summarize": return "总结要点，适合长文。"
        default: return ""
        }
    }
}

// MARK: - 单个服务编辑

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

    // MARK: 头部：名称、启用、测试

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

    // MARK: 连接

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

    // MARK: 用途（提示词）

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
            let to = TranslationViewModel.sameFamily(det, s.primaryLanguage) ? s.secondaryLanguage : s.primaryLanguage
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

// MARK: - 配置变更（纯函数，便于一次性写回与自测）

extension ServiceConfig {
    /// 去掉名称末尾所有「 · 用途」后缀，得到基础名称。
    var baseName: String {
        var name = name
        let suffixes = PromptPreset.all.map { " · \($0.title)" }
        while let suffix = suffixes.first(where: { name.hasSuffix($0) }) {
            name.removeLast(suffix.count)
        }
        return name
    }

    mutating func applyPurpose(_ p: PromptPreset) {
        systemPrompt = p.system
        userPrompt = p.user
        wordPrompt = p.id == "translate" ? PromptPreset.dictionary.user : ""
        manualTrigger = p.id != "translate" && p.id != "dictionary"
        name = p.id == "translate" ? baseName : "\(baseName) · \(p.title)"
    }

    mutating func applyProvider(_ p: ProviderPreset) {
        let oldName = ProviderPreset.matching(self)?.name
        let suffix = String(name.dropFirst(baseName.count))
        baseURL = p.baseURL
        if !p.model.isEmpty { model = p.model }
        if let oldName, baseName == oldName { name = p.name + suffix }
    }
}
