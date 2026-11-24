import AppKit
import Carbon.HIToolbox

public enum KeySimulator {
    public static func press(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .combinedSessionState)
        // 让用户仍按着的快捷键修饰键（如 ⌥）不影响模拟的组合键
        src?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents],
                                                        state: .eventSuppressionStateSuppressionInterval)
        let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    public static func copy() { press(keyCode(for: "c", fallback: kVK_ANSI_C), flags: .maskCommand) }
    public static func paste() { press(keyCode(for: "v", fallback: kVK_ANSI_V), flags: .maskCommand) }

    /// 按当前键盘布局找出按住 ⌘ 时产生指定字符的键位（Dvorak、Colemak 等布局下 ⌘C 不在 ANSI C 键上）。
    public static func keyCode(for char: Character, fallback: Int) -> CGKeyCode {
        let sources = [TISCopyCurrentKeyboardLayoutInputSource(), TISCopyCurrentASCIICapableKeyboardLayoutInputSource()]
        for case let source? in sources {
            guard let ptr = TISGetInputSourceProperty(source.takeRetainedValue(), kTISPropertyUnicodeKeyLayoutData) else { continue }
            let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
            let found: CGKeyCode? = data.withUnsafeBytes { raw in
                guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
                let cmdState = UInt32(cmdKey >> 8) & 0xFF
                for code in UInt16(0)..<UInt16(128) {
                    var dead: UInt32 = 0
                    var chars = [UniChar](repeating: 0, count: 4)
                    var len = 0
                    let st = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), cmdState, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
                    if st == noErr, len == 1, String(utf16CodeUnits: chars, count: 1).lowercased() == String(char) {
                        return CGKeyCode(code)
                    }
                }
                return nil
            }
            if let found { return found }
        }
        return CGKeyCode(fallback)
    }
}
