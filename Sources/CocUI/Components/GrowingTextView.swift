import SwiftUI
import AppKit

/// 多行输入框：回车翻译，⇧回车换行，高度随内容增长。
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
        tv.insertionPointColor = .labelColor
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
            effectiveAppearance.performAsCurrentDrawingAppearance {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font ?? .systemFont(ofSize: 14),
                    .foregroundColor: NSColor.labelColor.withAlphaComponent(0.58),
                ]
                (placeholder as NSString).draw(at: NSPoint(x: textContainerInset.width, y: textContainerInset.height), withAttributes: attrs)
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }
}
