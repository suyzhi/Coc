import AppKit
import CocCore

/// 透明舞台边距（四周留白，保证 3D 书页抬起与失焦模糊不被窗口矩形裁切）。
public struct StageInsets: Sendable, Equatable {
    public let horizontal: CGFloat
    public let top: CGFloat
    public let bottom: CGFloat

    public init(horizontal: CGFloat, top: CGFloat, bottom: CGFloat) {
        self.horizontal = horizontal
        self.top = top
        self.bottom = bottom
    }

    public static let translate = StageInsets(horizontal: 28, top: 26, bottom: 42)
}

/// 翻译面板的纯几何计算模块：窗口初始定位、屏幕边界约束、顶边锚定高度缩放与可见原点换算。
public enum PanelGeometry {
    public static let minCardWidth: CGFloat = 380
    public static let minContentHeight: CGFloat = 180

    public static func minPanelSize(insets: StageInsets = .translate) -> NSSize {
        NSSize(
            width: minCardWidth + insets.horizontal * 2,
            height: minContentHeight + insets.top + insets.bottom
        )
    }

    public static func panelWidth(for cardWidth: Double, insets: StageInsets = .translate) -> CGFloat {
        max(minCardWidth, CGFloat(cardWidth)) + insets.horizontal * 2
    }

    public static func cardWidth(from panelWidth: CGFloat, insets: StageInsets = .translate) -> Double {
        Double(max(minCardWidth, panelWidth - insets.horizontal * 2))
    }

    public static func visibleOrigin(of panelFrame: NSRect, insets: StageInsets = .translate) -> [Double] {
        [Double(panelFrame.minX + insets.horizontal), Double(panelFrame.maxY - insets.top)]
    }

    public static func initialFrame(
        cardWidth configuredWidth: Double,
        contentHeight: CGFloat,
        maxWindowHeight: Double,
        position: WindowPosition,
        mouseLocation: NSPoint,
        visibleFrame vf: NSRect,
        lastOrigin: [Double]?,
        insets: StageInsets = .translate
    ) -> NSRect {
        let cardWidth = max(minCardWidth, CGFloat(configuredWidth))
        let width = cardWidth + insets.horizontal * 2
        let minH = minContentHeight + insets.top + insets.bottom
        let maxH = CGFloat(maxWindowHeight) + insets.top + insets.bottom
        let height = min(max(contentHeight, minH), maxH)

        let visibleTopLeft: NSPoint
        switch position {
        case .mouse:
            visibleTopLeft = NSPoint(x: mouseLocation.x + 12, y: mouseLocation.y - 12)
        case .center:
            visibleTopLeft = NSPoint(x: vf.midX - cardWidth / 2, y: vf.maxY - vf.height * 0.18)
        case .last:
            if let o = lastOrigin, o.count == 2 {
                visibleTopLeft = NSPoint(x: o[0], y: o[1])
            } else {
                visibleTopLeft = NSPoint(x: vf.midX - cardWidth / 2, y: vf.maxY - vf.height * 0.18)
            }
        }
        let panelTopLeft = NSPoint(x: visibleTopLeft.x - insets.horizontal, y: visibleTopLeft.y + insets.top)
        let frame = NSRect(x: panelTopLeft.x, y: panelTopLeft.y - height, width: width, height: height)
        return clampedFrame(frame, to: vf, insets: insets)
    }

    public static func clampedFrame(_ frame: NSRect, to vf: NSRect, insets: StageInsets = .translate) -> NSRect {
        var r = frame
        if r.maxX - insets.horizontal > vf.maxX { r.origin.x = vf.maxX - r.width + insets.horizontal - 4 }
        if r.minX + insets.horizontal < vf.minX { r.origin.x = vf.minX - insets.horizontal + 4 }
        if r.maxY - insets.top > vf.maxY { r.origin.y = vf.maxY - r.height + insets.top }
        if r.minY + insets.bottom < vf.minY {
            // 下方空间不够：优先整体上移，仍不够则压缩高度
            r.origin.y = vf.minY - insets.bottom + 4
            if r.maxY - insets.top > vf.maxY {
                r.size.height = vf.height + insets.top + insets.bottom - 8
            }
        }
        return r
    }

    /// 内容高度变化时计算新窗口 frame，保持窗口顶边不动；高度变化不超过 1pt 时返回 nil。
    public static func resizedFrame(
        currentFrame: NSRect,
        contentHeight: CGFloat,
        maxWindowHeight: Double,
        visibleFrame: NSRect?,
        insets: StageInsets = .translate
    ) -> NSRect? {
        let maxH = CGFloat(maxWindowHeight) + insets.top + insets.bottom
        let minH = minContentHeight + insets.top + insets.bottom
        let target = min(max(contentHeight, minH), maxH).rounded()
        var frame = currentFrame
        guard abs(frame.height - target) > 1 else { return nil }
        let top = frame.maxY
        frame.size.height = target
        frame.origin.y = top - target
        if let vf = visibleFrame, frame.minY + insets.bottom < vf.minY {
            // 窗口底部超出屏幕：向上挪
            frame.origin.y = vf.minY - insets.bottom + 4
            if frame.maxY - insets.top > vf.maxY {
                frame.size.height = vf.maxY - frame.minY + insets.top
            }
        }
        return frame
    }
}
