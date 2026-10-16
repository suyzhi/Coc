import SwiftUI
import AppKit

// MARK: - 多行输入框：回车翻译，⇧回车换行，高度随内容增长

struct GrowingTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    var fontSize: CGFloat
    var placeholder: String
    var focusToken: Int
    var selectAllOnFocus = true
    var maxHeight: CGFloat = 220
    var onSubmit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        // 仅在超过最大高度时才显示滚动条（见 recalcHeight），避免滚动条占位改变文字宽度引起反复重排
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay
        scroll.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.frameChanged),
                                               name: NSView.frameDidChangeNotification, object: scroll.contentView)

        let tv = SubmitTextView()
        tv.delegate = context.coordinator
        tv.onSubmit = { context.coordinator.parent.onSubmit() }
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.font = .systemFont(ofSize: fontSize)
        tv.textColor = .labelColor
        tv.textContainerInset = NSSize(width: 0, height: 2)
        tv.textContainer?.lineFragmentPadding = 0
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.placeholder = placeholder
        tv.string = text
        scroll.documentView = tv
        context.coordinator.textView = tv
        DispatchQueue.main.async { context.coordinator.recalcHeight() }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = context.coordinator.textView else { return }
        if tv.string != text && !tv.hasMarkedText() {
            tv.string = text
            context.coordinator.recalcHeight()
        }
        if tv.font?.pointSize != fontSize {
            tv.font = .systemFont(ofSize: fontSize)
            context.coordinator.recalcHeight()
        }
        tv.placeholder = placeholder
        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            let selectAll = selectAllOnFocus
            DispatchQueue.main.async {
                tv.window?.makeFirstResponder(tv)
                if selectAll { tv.selectAll(nil) } else { tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0)) }
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GrowingTextView
        weak var textView: SubmitTextView?
        var lastFocusToken: Int

        init(_ parent: GrowingTextView) {
            self.parent = parent
            self.lastFocusToken = parent.focusToken - 1
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            if parent.text != tv.string { parent.text = tv.string }
            recalcHeight()
        }

        @objc func frameChanged() { recalcHeight() }

        func recalcHeight() {
            guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            // 文本视图宽度始终与可见区域一致（自动伸缩只按差值调整，初始宽度不对时会一直偏窄）
            if let scroll = tv.enclosingScrollView {
                let w = scroll.contentSize.width
                if w > 0, abs(tv.frame.width - w) > 0.5 { tv.setFrameSize(NSSize(width: w, height: tv.frame.height)) }
            }
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc).height + tv.textContainerInset.height * 2
            let minH = (tv.font?.boundingRectForFont.height ?? 18) + 4
            let h = min(max(used, minH), parent.maxHeight)
            let overflow = used > parent.maxHeight
            if let scroll = tv.enclosingScrollView, scroll.hasVerticalScroller != overflow {
                scroll.hasVerticalScroller = overflow
                scroll.scrollerStyle = .overlay
            }
            if abs(parent.height - h) > 0.5 {
                DispatchQueue.main.async {
                    self.parent.height = h
                    // 内容能完整显示时，复位滚动位置，避免首行被遮住
                    if used <= self.parent.maxHeight, let clip = tv.enclosingScrollView?.contentView, clip.bounds.origin.y != 0 {
                        clip.scroll(to: .zero)
                    }
                }
            }
            tv.needsDisplay = true
        }
    }
}

final class SubmitTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var placeholder = "" { didSet { if oldValue != placeholder { needsDisplay = true } } }

    override func keyDown(with event: NSEvent) {
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isReturn && !hasMarkedText() {
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if mods.contains(.shift) || mods.contains(.option) {
                insertNewlineIgnoringFieldEditor(nil)
            } else {
                onSubmit?()
            }
            return
        }
        super.keyDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !placeholder.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font ?? .systemFont(ofSize: 14),
                .foregroundColor: NSColor.placeholderTextColor,
            ]
            (placeholder as NSString).draw(at: NSPoint(x: textContainerInset.width, y: textContainerInset.height), withAttributes: attrs)
        }
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }
}

// MARK: - 窗口拖动区域

struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - 毛玻璃背景

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

// MARK: - 小图标按钮（悬停高亮 + 按压缩放）

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let symbol: String
    var help: String = ""
    var active = false
    var size: CGFloat = 12
    var tint: Color = .accentColor
    var rotation: Double = 0
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(active ? tint : (hover ? Color.primary : Color.secondary))
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(rotation))
                .frame(width: size + 13, height: size + 11)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(hover ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(help)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    }
}

/// 点击后图标短暂变为对勾的复制按钮。
struct CopyButton: View {
    let text: () -> String
    var help = "复制"
    @State private var copied = false

    var body: some View {
        IconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: help, active: copied, tint: .green) {
            Clipboard.copy(text())
            withAnimation(.snappy) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation(.snappy) { copied = false } }
        }
    }
}

// MARK: - 加载骨架（流光动画）

struct ShimmerLines: View {
    var lines = 2
    @State private var phase: CGFloat = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(0..<lines, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 9)
                    .frame(maxWidth: i == lines - 1 ? 160 : .infinity, alignment: .leading)
            }
        }
        .overlay(
            GeometryReader { g in
                LinearGradient(colors: [.clear, Color.white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.5)
                    .offset(x: phase * g.size.width)
            }
            .mask(VStack(alignment: .leading, spacing: 7) {
                ForEach(0..<lines, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4).frame(height: 9)
                        .frame(maxWidth: i == lines - 1 ? 160 : .infinity, alignment: .leading)
                }
            })
        )
        .padding(.vertical, 3)
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { phase = 1.5 }
        }
    }
}

// MARK: - 服务图标徽章

struct ServiceBadge: View {
    let type: ServiceType
    var size: CGFloat = 18

    var colors: [Color] {
        switch type {
        case .google: return [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.2, green: 0.66, blue: 0.33)]
        case .apple: return [Color(white: 0.45), Color(white: 0.25)]
        case .deepl: return [Color(red: 0.06, green: 0.17, blue: 0.33), Color(red: 0.2, green: 0.4, blue: 0.7)]
        case .openai: return [Color(red: 0.45, green: 0.36, blue: 0.98), Color(red: 0.78, green: 0.35, blue: 0.9)]
        case .claude: return [Color(red: 0.85, green: 0.47, blue: 0.34), Color(red: 0.93, green: 0.62, blue: 0.4)]
        }
    }

    var body: some View {
        Image(systemName: type.symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}

// MARK: - Markdown 文本（AI 结果）

struct RichText: View {
    let text: String
    let markdown: Bool
    let fontSize: CGFloat
    var streaming = false

    var body: some View {
        Group {
            if markdown, let attr = Self.parse(text) {
                Text(attr) + caret
            } else {
                Text(verbatim: text) + caret
            }
        }
        .font(.system(size: fontSize))
        .lineSpacing(3)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 流式输出时在末尾显示的光标
    private var caret: Text {
        streaming ? Text(" ▍").foregroundColor(.accentColor.opacity(0.7)) : Text("")
    }

    static func parse(_ text: String) -> AttributedString? {
        // 标题行转为加粗、列表符号统一，其他交给内联 Markdown 解析
        let pre = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let l = String(line)
            if let r = l.range(of: #"^\s{0,3}#{1,6}\s+"#, options: .regularExpression) {
                return "**" + l[r.upperBound...] + "**"
            }
            if let r = l.range(of: #"^(\s*)[-*+]\s+"#, options: .regularExpression) {
                let indent = l[r].prefix { $0 == " " }
                return indent + "• " + l[r.upperBound...]
            }
            return l
        }.joined(separator: "\n")
        return try? AttributedString(markdown: pre, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible))
    }
}

// MARK: - 高度测量

struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension View {
    func measureHeight(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
            .onPreferenceChange(HeightKey.self, perform: onChange)
    }
}
