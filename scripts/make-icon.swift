// 生成应用图标：swift scripts/make-icon.swift <输出.icns>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Coc.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let inset = s * 0.09
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
    NSGradient(colors: [NSColor(calibratedRed: 0.36, green: 0.42, blue: 0.98, alpha: 1),
                        NSColor(calibratedRed: 0.62, green: 0.33, blue: 0.93, alpha: 1)])!.draw(in: path, angle: -60)
    // 气泡
    let bubble = NSBezierPath(roundedRect: NSRect(x: rect.minX + rect.width * 0.16, y: rect.minY + rect.height * 0.24,
                                                  width: rect.width * 0.68, height: rect.height * 0.56),
                              xRadius: rect.width * 0.14, yRadius: rect.width * 0.14)
    NSColor.white.withAlphaComponent(0.96).setFill()
    bubble.fill()
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: rect.minX + rect.width * 0.30, y: rect.minY + rect.height * 0.26))
    tail.line(to: NSPoint(x: rect.minX + rect.width * 0.24, y: rect.minY + rect.height * 0.13))
    tail.line(to: NSPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.26))
    tail.close()
    tail.fill()
    let para = NSMutableParagraphStyle()
    para.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: rect.height * 0.36, weight: .heavy),
        .foregroundColor: NSColor(calibratedRed: 0.45, green: 0.36, blue: 0.95, alpha: 1),
        .paragraphStyle: para,
    ]
    let text = "译" as NSString
    let size = text.size(withAttributes: attrs)
    text.draw(in: NSRect(x: rect.minX, y: rect.minY + rect.height * 0.52 - size.height / 2, width: rect.width, height: size.height), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out]
try! p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "icon -> \(out)" : "iconutil failed")
