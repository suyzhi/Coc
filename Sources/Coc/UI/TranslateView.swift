import SwiftUI

struct TranslateView: View {
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var speaker = Speaker.shared
    @State private var inputHeight: CGFloat = 22
    @State private var sourceHover = false
    @State private var swapTurns = 0.0
    var onClose: () -> Void
    var onOpenSettings: () -> Void
    var onOpenHistory: () -> Void

    private var fontSize: CGFloat { settings.data.fontSize }
    static let toolbarHeight: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            // 内容宽度固定为窗口宽度：滚动条出现/消失时不改变宽度，避免文字重排 → 高度变化 → 窗口反复伸缩闪烁
            GeometryReader { geo in
            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    sourceBox
                    languageBar
                    if vm.results.isEmpty {
                        emptyServices
                    }
                    ForEach(Array(vm.results.enumerated()), id: \.element.id) { index, r in
                        ResultCard(result: r, vm: vm, index: index, fontSize: fontSize)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .padding(.top, 2)
                .frame(width: geo.size.width)
                .measureHeight { h in
                    let total = h + Self.toolbarHeight
                    if abs(vm.contentHeight - total) > 0.5 { vm.contentHeight = total }
                }
            }
            .scrollIndicators(.automatic)
            }
        }
        .background(VisualEffectBackground())
        .ignoresSafeArea()
    }

    // MARK: 顶栏

    private var toolbar: some View {
        HStack(spacing: 2) {
            IconButton(symbol: vm.pinned ? "pin.fill" : "pin", help: "钉住窗口（⌘P）：失去焦点时不自动关闭", active: vm.pinned,
                       rotation: vm.pinned ? 0 : 45) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { vm.pinned.toggle() }
            }

            HStack(spacing: 5) {
                Image(systemName: vm.mode.symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(vm.mode.title)
                    .font(.system(size: 11, weight: .semibold))
                    .contentTransition(.opacity)
                if vm.busy {
                    ProgressView().controlSize(.mini).transition(.scale.combined(with: .opacity))
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .padding(.leading, 2)
            .animation(.snappy, value: vm.mode)

            Spacer(minLength: 0)
            IconButton(symbol: vm.favorite ? "star.fill" : "star", help: "收藏（⌘S）", active: vm.favorite, tint: .yellow) {
                vm.toggleFavorite()
            }
            .symbolEffect(.bounce, value: vm.favorite)
            Menu {
                Button("历史记录与收藏", systemImage: "clock.arrow.circlepath") { onOpenHistory() }
                Button("偏好设置…", systemImage: "gearshape") { onOpenSettings() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 25, height: 23)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("更多")
            IconButton(symbol: "xmark", help: "关闭（Esc）") { onClose() }
        }
        .padding(.horizontal, 8)
        .frame(height: Self.toolbarHeight)
        .background(WindowDragArea())
    }

    // MARK: 原文区

    private var sourceBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            GrowingTextView(text: $vm.input, height: $inputHeight, fontSize: fontSize,
                            placeholder: "输入文本，回车翻译",
                            focusToken: vm.focusToken, selectAllOnFocus: vm.focusSelectAll, maxHeight: 240) {
                vm.translate()
            }
            .frame(height: inputHeight)
            .animation(.easeOut(duration: 0.15), value: inputHeight)

            if let hint = vm.hint {
                Label(hint, systemImage: "info.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            HStack(spacing: 0) {
                if let d = vm.detected, vm.sourceLang == .auto {
                    Text(d.displayName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    IconButton(symbol: speaker.speakingID == "source" ? "stop.fill" : "speaker.wave.2", help: "朗读原文", size: 11) {
                        Speaker.shared.toggle(vm.input, language: vm.detected ?? LanguageDetector.detect(vm.input), id: "source")
                    }
                    CopyButton(text: { vm.input }, help: "复制原文")
                    IconButton(symbol: "xmark.circle", help: "清空（⌘K）", size: 11) {
                        withAnimation(.snappy) { vm.clearInput() }
                    }
                }
                .opacity(sourceHover && !vm.input.isEmpty ? 1 : 0)
            }
            .frame(height: 22)
        }
        .padding(.horizontal, 11)
        .padding(.top, 9)
        .padding(.bottom, 3)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(sourceHover ? 0.07 : 0.05))
        )
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { sourceHover = h } }
        .animation(.snappy, value: vm.hint)
        .animation(.snappy, value: vm.detected)
    }

    // MARK: 语言栏

    private var languageBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                languageMenu(selection: $vm.sourceLang, autoTitle: "自动检测")
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { swapTurns += 180 }
                    vm.swapLanguages()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(swapTurns))
                        .frame(width: 26, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .help("交换语言")
                languageMenu(selection: $vm.targetLang, autoTitle: vm.currentTarget.displayName, autoIcon: true)
            }
            .padding(.horizontal, 4)
            .background(Capsule().fill(Color.primary.opacity(0.05)))

            Spacer(minLength: 0)

            Button {
                vm.translate()
            } label: {
                Image(systemName: "arrow.forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                                                             startPoint: .top, endPoint: .bottom)))
                    .shadow(color: Color.accentColor.opacity(0.35), radius: 4, y: 2)
            }
            .buttonStyle(PressableStyle())
            .help("翻译（回车）· 重试（⌘R）")
        }
        .padding(.horizontal, 2)
    }

    private func languageMenu(selection: Binding<Language>, autoTitle: String, autoIcon: Bool = false) -> some View {
        Menu {
            Button(autoIcon ? "自动（\(autoTitle)）" : autoTitle) { choose(selection, .auto) }
            Divider()
            ForEach(Language.concrete) { lang in
                Button(lang.displayName) { choose(selection, lang) }
            }
        } label: {
            HStack(spacing: 3) {
                if selection.wrappedValue == .auto && autoIcon {
                    Image(systemName: "wand.and.sparkles").font(.system(size: 9))
                }
                Text(selection.wrappedValue == .auto ? autoTitle : selection.wrappedValue.displayName)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func choose(_ selection: Binding<Language>, _ lang: Language) {
        guard selection.wrappedValue != lang else { return }
        selection.wrappedValue = lang
        if !vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { vm.translate() }
    }

    private var emptyServices: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up.slash").font(.title2).foregroundStyle(.tertiary)
            Text("还没有启用翻译服务").font(.system(size: 12)).foregroundStyle(.secondary)
            Button("去添加") { onOpenSettings() }.controlSize(.small).buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
    }
}

// MARK: - 结果卡片

struct ResultCard: View {
    @ObservedObject var result: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var speaker = Speaker.shared
    let index: Int
    let fontSize: CGFloat
    @State private var showReasoning = false
    @State private var hover = false
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !result.collapsed {
                content
                    .padding(.top, 7)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)),
                                            removal: .opacity))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.055 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(result.error != nil ? Color.red.opacity(0.35) : Color.primary.opacity(0.07), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 6)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).delay(Double(index) * 0.04)) { appeared = true }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: result.collapsed)
        .animation(.easeOut(duration: 0.2), value: result.error)
    }

    private var header: some View {
        HStack(spacing: 7) {
            ServiceBadge(type: result.config.type, size: 17)
            Text(result.config.name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if result.loading {
                ProgressView().controlSize(.mini).transition(.opacity)
            } else if result.collapsed && !result.started && result.config.manualTrigger {
                Text("点击请求")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                if !result.text.isEmpty && !result.collapsed {
                    IconButton(symbol: speaker.speakingID == result.id.uuidString ? "stop.fill" : "speaker.wave.2", help: "朗读", size: 11) {
                        Speaker.shared.toggle(result.text, language: vm.lastRequest?.to ?? .en, id: result.id.uuidString)
                    }
                    CopyButton(text: { result.text }, help: "复制（⌘\(index + 1)）")
                }
                if result.started && !result.loading {
                    IconButton(symbol: "arrow.clockwise", help: "重新请求", size: 11) { vm.run(result) }
                }
            }
            .opacity(hover ? 1 : 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(result.collapsed ? 0 : 90))
                .frame(width: 18, height: 20)
        }
        .frame(height: 22)
        .contentShape(Rectangle())
        .onTapGesture { vm.toggleCollapse(result) }
    }

    @ViewBuilder
    private var content: some View {
        if let err = result.error {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red.opacity(0.8))
                Text(err)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("重试") { vm.run(result) }.controlSize(.small)
            }
            .font(.system(size: 12))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !result.reasoning.isEmpty {
                    DisclosureGroup(isExpanded: $showReasoning) {
                        Text(result.reasoning)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } label: {
                        Label(result.text.isEmpty ? "思考中…" : "思考过程", systemImage: "brain")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .symbolEffect(.pulse, isActive: result.text.isEmpty && result.loading)
                    }
                }
                if result.text.isEmpty {
                    if result.loading && result.reasoning.isEmpty {
                        ShimmerLines(lines: 2).transition(.opacity)
                    } else if !result.started {
                        Text("回车开始翻译").font(.system(size: 12)).foregroundStyle(.tertiary)
                    }
                } else {
                    RichText(text: result.text, markdown: result.config.type.isAI, fontSize: fontSize,
                             streaming: result.loading)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: result.text.isEmpty)
        }
    }
}
