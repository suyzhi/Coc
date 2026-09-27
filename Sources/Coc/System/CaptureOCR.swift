import AppKit
@preconcurrency import Vision
import AVFoundation

enum ScreenCapture {
    /// 调用系统交互式截图（框选区域，按空格可切换窗口模式，Esc 取消）。返回 nil 表示取消。
    static func captureRegion() async -> CGImage? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("coc-shot-\(UUID().uuidString).png")
        let ok: Bool = await withCheckedContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-i", "-x", "-r", url.path]
            p.terminationHandler = { _ in cont.resume(returning: true) }
            do { try p.run() } catch { cont.resume(returning: false) }
        }
        defer { try? FileManager.default.removeItem(at: url) }
        guard ok, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return img
    }
}

enum OCR {
    static func recognize(_ image: CGImage, languages: [Language], mergeParagraphs: Bool) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            let request = VNRecognizeTextRequest { req, err in
                if let err { cont.resume(throwing: err); return }
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                cont.resume(returning: assemble(obs, merge: mergeParagraphs))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            let codes = languages.compactMap(\.visionCode)
            if !codes.isEmpty { request.recognitionLanguages = codes }
            DispatchQueue.global(qos: .userInitiated).async {
                do { try VNImageRequestHandler(cgImage: image).perform([request]) }
                catch { cont.resume(throwing: error) }
            }
        }
    }

    /// 按从上到下的阅读顺序拼接；可选把同一段落的行合并。
    private static func assemble(_ obs: [VNRecognizedTextObservation], merge: Bool) -> String {
        let lines: [(text: String, box: CGRect)] = obs.compactMap { o in
            guard let c = o.topCandidates(1).first else { return nil }
            return (c.string, o.boundingBox)
        }
        guard !lines.isEmpty else { return "" }
        let sorted = lines.sorted { a, b in
            if abs(a.box.midY - b.box.midY) < min(a.box.height, b.box.height) * 0.5 { return a.box.minX < b.box.minX }
            return a.box.midY > b.box.midY
        }
        guard merge else { return sorted.map(\.text).joined(separator: "\n") }

        let avgHeight = sorted.map(\.box.height).reduce(0, +) / CGFloat(sorted.count)
        var out = sorted[0].text
        for i in 1..<sorted.count {
            let prev = sorted[i - 1], cur = sorted[i]
            let gap = prev.box.minY - cur.box.maxY
            let sameRow = abs(prev.box.midY - cur.box.midY) < avgHeight * 0.5
            let prevEndsSentence = prev.text.range(of: #"[.!?。！？:：;；]$"#, options: .regularExpression) != nil
            let indentChanged = abs(prev.box.minX - cur.box.minX) > 0.05
            let newParagraph = gap > avgHeight * 0.8 || (prevEndsSentence && (indentChanged || prev.box.maxX < 0.8 * (sorted.map(\.box.maxX).max() ?? 1)))
            if sameRow {
                out += "  " + cur.text
            } else if newParagraph {
                out += "\n" + cur.text
            } else if TextProcessor.isCJK(out.last) || TextProcessor.isCJK(cur.text.first) {
                out += cur.text
            } else if out.hasSuffix("-") {
                out.removeLast(); out += cur.text
            } else {
                out += " " + cur.text
            }
        }
        return out
    }
}

@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    @Published private(set) var speakingID: String?
    override init() {
        super.init()
        synth.delegate = self
    }

    func toggle(_ text: String, language: Language, id: String) {
        if synth.isSpeaking {
            let same = speakingID == id
            synth.stopSpeaking(at: .immediate)
            speakingID = nil
            if same { return }
        }
        let utt = AVSpeechUtterance(string: text)
        utt.voice = AVSpeechSynthesisVoice(language: language.speechCode)
        utt.rate = AVSpeechUtteranceDefaultSpeechRate
        speakingID = id
        synth.speak(utt)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        speakingID = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingID = nil }
    }
}

/// 屏幕中下方短暂出现的提示条。
@MainActor
enum Toast {
    private static var window: NSPanel?
    private static var hideWork: DispatchWorkItem?

    static func show(_ message: String, symbol: String = "checkmark.circle.fill") {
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

        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = effect
        let size = effect.fittingSize
        effect.layer?.cornerRadius = size.height / 2
        effect.layer?.cornerCurve = .continuous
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
