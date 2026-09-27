import AppKit

if CommandLine.arguments.contains("--selftest") {
    setvbuf(stdout, nil, _IOLBF, 0)
    Task { exit(await SelfTest.run()) }
    dispatchMain()
}

// 单实例：如果已有实例在运行，则激活它后退出
let bundleID = Bundle.main.bundleIdentifier ?? "local.coc.translator"
let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
if !others.isEmpty, Bundle.main.bundlePath.hasSuffix(".app") {
    others.first?.activate()
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
