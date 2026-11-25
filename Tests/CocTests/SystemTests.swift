import Foundation
import CoreGraphics
import Testing
import CocSystem

@Suite("CocSystem 模块测试")
struct SystemTests {
    @Test("OCR 行排序与段落合并")
    func ocrAssemble() {
        let lines: [OCR.RecognizedLine] = [
            .init(text: "second line of para.", box: CGRect(x: 0.1, y: 0.72, width: 0.5, height: 0.05)),
            .init(text: "First line of", box: CGRect(x: 0.1, y: 0.80, width: 0.8, height: 0.05)),
            .init(text: "Next paragraph", box: CGRect(x: 0.1, y: 0.50, width: 0.4, height: 0.05)),
        ]
        #expect(OCR.assemble(lines, merge: true) == "First line of second line of para.\nNext paragraph")
        #expect(OCR.assemble(lines, merge: false) == "First line of\nsecond line of para.\nNext paragraph")
    }

    @Test("OCR 中文无缝拼接与同行双空格")
    func ocrCJKAndSameRow() {
        let cjkLines: [OCR.RecognizedLine] = [
            .init(text: "第一行中文", box: CGRect(x: 0.1, y: 0.80, width: 0.8, height: 0.05)),
            .init(text: "第二行继续", box: CGRect(x: 0.1, y: 0.72, width: 0.5, height: 0.05)),
        ]
        #expect(OCR.assemble(cjkLines, merge: true) == "第一行中文第二行继续")

        let rowLines: [OCR.RecognizedLine] = [
            .init(text: "Right", box: CGRect(x: 0.6, y: 0.80, width: 0.2, height: 0.05)),
            .init(text: "Left", box: CGRect(x: 0.1, y: 0.80, width: 0.2, height: 0.05)),
        ]
        #expect(OCR.assemble(rowLines, merge: true) == "Left  Right")
    }

    @Test("终端 Bundle ID 与应用内核识别")
    func terminalAndEngineDetection() {
        #expect(SelectionReader.isTerminalBundleID("com.apple.Terminal"))
        #expect(SelectionReader.isTerminalBundleID("com.mitchellh.ghostty"))
        #expect(SelectionReader.isTerminalBundleID("com.example.myterm"))
        #expect(!SelectionReader.isTerminalBundleID("com.apple.Safari"))
        #expect(!SelectionReader.isTerminalBundleID(nil))

        #expect(AppInspector.engine(forFrameworkNames: ["Electron Framework.framework"]) == .electron)
        #expect(AppInspector.engine(forFrameworkNames: ["Google Chrome Framework.framework"]) == .chromium)
        #expect(AppInspector.engine(forFrameworkNames: ["Arc Framework.framework"]) == .chromium)
        #expect(AppInspector.engine(forFrameworkNames: ["Sparkle.framework"]) == .native)
    }

    @Test("快捷键修饰键显示与功能键判定")
    func keyNamesFormatting() {
        let mods = KeyNames.carbonModifiers(from: [.command, .shift])
        #expect(KeyNames.modifierString(mods) == "⇧⌘")
        #expect(!KeyNames.isFunctionKey(KeyNames.escapeKeyCode))
        #expect(KeyNames.deleteKeyCodes.count == 2)
    }
}
