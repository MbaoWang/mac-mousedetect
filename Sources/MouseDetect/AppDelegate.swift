import AppKit
import MouseDetectCore
import os
import ServiceManagement

let logger = Logger(subsystem: "io.github.mbaowang.MouseDetect", category: "app")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let overridesKey = "deviceOverrides"
    private static let retryInterval: TimeInterval = 3

    private let watcher = HIDWatcher()
    private let seizer = TrackpadSeizer()
    private var hotKey: HotKey?
    private var statusItem: NSStatusItem?
    private var retryTimer: Timer?
    private var status = TrackpadStatus.enabled
    private var policy = LockPolicy()

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitOtherInstances()
        policy.overrides = UserDefaults.standard.dictionary(forKey: Self.overridesKey) as? [String: Bool] ?? [:]

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        // 滑鼠沒電但接收器還插著時，這是只靠鍵盤就能救回觸控板的方法。
        hotKey = HotKey { [weak self] in self?.togglePause() }

        observeSessionChanges()
        if !InputMonitoring.isGranted { InputMonitoring.request() }

        watcher.onChange = { [weak self] in self?.refresh() }
        watcher.start()
        refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        seizer.reconcile(to: [])
    }

    // MARK: - 狀態

    private func refresh() {
        policy.devices = Array(watcher.devices.values)
        seizer.reconcile(to: policy.interfacesToSeize)

        let newStatus = TrackpadStatus.resolve(policy: policy, held: seizer.held, failures: seizer.failures)
        if newStatus != status { logger.notice("\(newStatus.logTitle, privacy: .public)") }
        status = newStatus
        updateIcon()
        updateRetryTimer()
    }

    /// 失敗時持續重試，這樣剛授權、或介面剛列舉完時會自動恢復。
    private func updateRetryTimer() {
        if seizer.failures.isEmpty {
            retryTimer?.invalidate()
            retryTimer = nil
        } else if retryTimer == nil {
            retryTimer = Timer.scheduledTimer(withTimeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    private func observeSessionChanges() {
        let center = NSWorkspace.shared.notificationCenter
        for (name, selector) in [
            (NSWorkspace.willSleepNotification, #selector(willSleep)),
            (NSWorkspace.didWakeNotification, #selector(didWake)),
            (NSWorkspace.sessionDidResignActiveNotification, #selector(sessionDidResignActive)),
            (NSWorkspace.sessionDidBecomeActiveNotification, #selector(sessionDidBecomeActive)),
        ] {
            center.addObserver(self, selector: selector, name: name, object: nil)
        }
    }

    @objc private func willSleep() {
        policy.isAsleep = true
        refresh()
    }

    @objc private func didWake() {
        policy.isAsleep = false
        refresh()
    }

    @objc private func sessionDidResignActive() {
        policy.isSessionInactive = true
        refresh()
    }

    @objc private func sessionDidBecomeActive() {
        policy.isSessionInactive = false
        refresh()
    }

    /// 同時開兩份時，其中一份暫停了，另一份仍會佔住觸控板。以最後開啟的為準。
    private func quitOtherInstances() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        where app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            app.terminate()
        }
    }

    @objc private func togglePause() {
        policy.isPaused.toggle()
        refresh()
    }

    // MARK: - 選單

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        button.image = NSImage(systemSymbolName: status.symbol, accessibilityDescription: status.title)
        button.toolTip = status.title
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(disabledItem(status.title))
        if case .needsPermission = status {
            menu.addItem(item("開啟「輸入監控」設定…", #selector(openPermissionSettings)))
        }

        menu.addItem(.separator())
        menu.addItem(disabledItem("連接時停用觸控板："))
        let pointers = policy.pointers
        if pointers.isEmpty { menu.addItem(disabledItem("（沒有外接滑鼠）")) }
        for pointer in pointers {
            let entry = item(pointer.name, #selector(toggleDevice), checked: pointer.triggersLock)
            entry.representedObject = pointer.id
            menu.addItem(entry)
        }

        menu.addItem(.separator())
        let pause = item("暫停（恢復觸控板）", #selector(togglePause), checked: policy.isPaused)
        if hotKey?.isRegistered == true {
            pause.keyEquivalent = "t"
            pause.keyEquivalentModifierMask = [.control, .option, .command]
        }
        menu.addItem(pause)
        menu.addItem(item("登入時啟動", #selector(toggleLoginItem), checked: SMAppService.mainApp.status == .enabled))
        menu.addItem(item("拷貝診斷資訊", #selector(copyDiagnostics)))
        menu.addItem(.separator())
        menu.addItem(item("結束 MouseDetect", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector, checked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func toggleDevice(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        policy.overrides[id] = sender.state != .on
        UserDefaults.standard.set(policy.overrides, forKey: Self.overridesKey)
        refresh()
    }

    @objc private func toggleLoginItem() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func openPermissionSettings() {
        InputMonitoring.request()
        InputMonitoring.openSettings()
    }

    @objc private func copyDiagnostics() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            Diagnostics.report(devices: policy.devices, seizer: seizer), forType: .string
        )
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension TrackpadStatus {
    var title: String {
        switch self {
        case .noBuiltInTrackpad: "這台 Mac 沒有內建觸控板"
        case .enabled: "觸控板使用中"
        case .paused: "已暫停，觸控板使用中"
        case .disabled(let mice): "觸控板已停用（\(mice.joined(separator: "、"))）"
        case .needsPermission: "無法停用觸控板：需要「輸入監控」權限"
        case .failed(let code): "無法停用觸控板：錯誤 \(Diagnostics.code(code))"
        }
    }

    /// 寫入系統記錄用，不含裝置名稱（名稱裡可能有使用者的姓名）。
    var logTitle: String {
        if case .disabled = self { "觸控板已停用" } else { title }
    }

    var symbol: String {
        switch self {
        case .noBuiltInTrackpad, .enabled: "rectangle.and.hand.point.up.left"
        case .paused: "pause.circle"
        case .disabled: "computermouse.fill"
        case .needsPermission, .failed: "exclamationmark.triangle"
        }
    }
}
