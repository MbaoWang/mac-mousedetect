import AppKit

if CommandLine.arguments.contains("--diagnose") {
    let watcher = HIDWatcher()
    watcher.start()
    print(Diagnostics.report(devices: Array(watcher.devices.values)))
    exit(0)
}

let delegate = AppDelegate()
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
