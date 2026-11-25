import AppKit
import CocCore
import CocServices
import CocSystem
import CocUI

/// 协调所有翻译与 OCR 业务流程（划词、输入、截图、剪贴板、静默 OCR、划词替换）。
@MainActor
final class ActionCoordinator {
    private let windows: WindowManager
    private let translator: any TranslationClient
    private var translateWindow: TranslateWindowController { windows.translateWindow }

    init(windows: WindowManager, translator: any TranslationClient = DefaultTranslationClient.shared) {
        self.windows = windows
        self.translator = translator
    }

    func perform(_ action: HotkeyAction) {
        switch action {
        case .selection: translateSelection()
        case .input: windows.showInput()
        case .screenshot: screenshotTranslate()
        case .clipboard: clipboardTranslate()
        case .ocr: silentOCR()
        case .replace: replaceSelection()
        }
    }

    private func translateSelection() {
        Task { @MainActor in
            let settings = AppSettings.shared.data
            let raw = await SelectionReader.selectedText(allowCopyFallback: settings.useCopyFallback)
            if let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                translateWindow.show(text: TextProcessor.prepare(raw), mode: .selection)
            } else {
                let hint = Permissions.accessibilityGranted
                    ? "未获取到选中的文本，可直接输入"
                    : "未获取到选中文本：请在「设置 → 通用」中授予辅助功能权限"
                translateWindow.show(text: "", mode: .input, translate: false, hint: hint)
            }
        }
    }

    private func clipboardTranslate() {
        let text = Clipboard.readString() ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translateWindow.show(text: "", mode: .clipboard, translate: false, hint: "剪贴板中没有文本")
        } else {
            translateWindow.show(text: TextProcessor.prepare(text), mode: .clipboard)
        }
    }

    private func captureAndRecognize() async -> String? {
        if !Permissions.screenRecordingGranted {
            Permissions.requestScreenRecording()
        }
        if translateWindow.isVisible && !translateWindow.vm.pinned { translateWindow.close() }
        guard let image = await ScreenCapture.captureRegion() else { return nil }
        let s = AppSettings.shared.data
        do {
            return try await OCR.recognize(image, languages: s.ocrLanguages, mergeParagraphs: s.ocrMergeParagraphs)
        } catch {
            Toast.show("文字识别失败：\(error.localizedDescription)", symbol: "xmark.octagon")
            return nil
        }
    }

    private func screenshotTranslate() {
        Task { @MainActor in
            guard let text = await captureAndRecognize() else { return }
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let hint = Permissions.screenRecordingGranted ? "没有识别到文字" : "没有识别到文字：可能缺少「屏幕录制」权限"
                translateWindow.show(text: "", mode: .screenshot, translate: false, hint: hint)
            } else {
                translateWindow.show(text: TextProcessor.prepare(text), mode: .screenshot)
            }
        }
    }

    private func silentOCR() {
        Task { @MainActor in
            guard let text = await captureAndRecognize() else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                Toast.show("没有识别到文字", symbol: "text.magnifyingglass")
                return
            }
            Clipboard.copy(trimmed)
            if AppSettings.shared.data.ocrShowHUD {
                Toast.show("已复制识别文字（\(trimmed.count) 字）", symbol: "text.viewfinder")
            }
        }
    }

    private func replaceSelection() {
        Task { @MainActor in
            guard Permissions.accessibilityGranted else {
                Permissions.requestAccessibility()
                Toast.show("需要辅助功能权限", symbol: "lock.shield")
                return
            }
            guard let raw = await SelectionReader.selectedText(allowCopyFallback: true),
                  !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                Toast.show("没有选中文本", symbol: "character.cursor.ibeam")
                return
            }
            let services = AppSettings.shared.enabledServices
            guard let service = services.first(where: { !$0.manualTrigger }) ?? services.first else {
                Toast.show("没有可用的翻译服务", symbol: "exclamationmark.triangle")
                return
            }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let det = LanguageDetector.detect(text)
            let s = AppSettings.shared.data
            let to = Language.resolveTarget(for: det, primary: s.primaryLanguage, secondary: s.secondaryLanguage)
            let req = TranslateRequest(text: text, from: .auto, detected: det, to: to, isWord: false)
            Toast.show("正在用 \(service.name) 翻译…", symbol: "hourglass")
            do {
                let result = try await translator.translate(service, req)
                guard !result.isEmpty else { throw TranslateError("结果为空") }
                await SelectionReader.replaceSelection(with: result)
                Toast.show("已替换为\(to.displayName)")
            } catch {
                Toast.show("翻译失败：\(error.localizedDescription)", symbol: "xmark.octagon")
            }
        }
    }
}
