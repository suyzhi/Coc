import AppKit

/// 屏幕中下方短暂出现的提示条。
@MainActor
public enum Toast {
    private static var window: NSPanel?
    private static var hideWork: DispatchWorkItem?

    public static func show(_ message: String, symbol: String = "checkmark.circle.fill") {
        hideWork?.cancel()
        window?.orderOut(nil)

        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 2
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = .controlAccentColor
        let stack = NSStackView(views: [icon, label])
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 16)

        let container: NSView
        let size: NSSize
        if #available(macOS 26.0, *) {
            stack.translatesAutoresizingMaskIntoConstraints = false
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 420).isActive = true
            size = stack.fittingSize
            stack.frame = NSRect(origin: .zero, size: size)
            let glass = NSGlassEffectView(frame: NSRect(origin: .zero, size: size))
            glass.style = .regular
            glass.cornerRadius = size.height / 2
            glass.tintColor = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(white: 0.12, alpha: 0.50)
                    : NSColor(white: 0.98, alpha: 0.52)
            }
            glass.contentView = stack
            container = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.addSubview(stack)
            stack.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
                stack.topAnchor.constraint(equalTo: effect.topAnchor),
                stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
                label.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
            ])
            size = effect.fittingSize
            effect.layer?.cornerRadius = size.height / 2
            effect.layer?.cornerCurve = .continuous
            container = effect
        }

        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        if #available(macOS 26.0, *) {
            // NSGlassEffectView 自带光学边缘渲染，关闭 borderless 窗口阴影避免黑框伪影
            panel.hasShadow = false
        } else {
            panel.hasShadow = true
        }
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = container
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        var final = NSRect(x: 0, y: 0, width: size.width, height: size.height)
        if let f = screen?.visibleFrame {
            final.origin = NSPoint(x: f.midX - size.width / 2, y: f.minY + 120)
        }
        // 自下而上弹出 + 淡入
        panel.setFrame(final.offsetBy(dx: 0, dy: -14), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.2, 0.4, 1)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(final, display: true)
        }
        window = panel

        let work = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                panel.animator().alphaValue = 0
                panel.animator().setFrame(final.offsetBy(dx: 0, dy: 8), display: true)
            }) {
                panel.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }
}
