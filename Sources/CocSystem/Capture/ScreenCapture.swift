import AppKit

public enum ScreenCapture {
    /// 调用系统交互式截图（框选区域，按空格可切换窗口模式，Esc 取消）。返回 nil 表示取消。
    public static func captureRegion() async -> CGImage? {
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
