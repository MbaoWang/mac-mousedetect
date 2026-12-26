import Foundation
import IOKit
import IOKit.hid
import MouseDetectCore

/// 用 IOKit 通知追蹤目前所有 HID 介面。只讀 registry、不開啟裝置，所以不需要任何權限。
@MainActor
final class HIDWatcher {
    private(set) var devices: [UInt64: HIDDeviceInfo] = [:]
    var onChange: (() -> Void)?

    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)

        let existing = subscribe(port, to: kIOFirstMatchNotification) { refcon, iterator in
            let watcher = Unmanaged<HIDWatcher>.fromOpaque(refcon!).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.added(iterator) }
        }
        if let existing { added(existing) }

        let terminated = subscribe(port, to: kIOTerminatedNotification) { refcon, iterator in
            let watcher = Unmanaged<HIDWatcher>.fromOpaque(refcon!).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.removed(iterator) }
        }
        if let terminated { removed(terminated) }
    }

    private func subscribe(
        _ port: IONotificationPortRef,
        to notification: String,
        callback: @escaping IOServiceMatchingCallback
    ) -> io_iterator_t? {
        var iterator: io_iterator_t = 0
        let result = IOServiceAddMatchingNotification(
            port, notification, IOServiceMatching("IOHIDDevice"),
            callback, Unmanaged.passUnretained(self).toOpaque(), &iterator
        )
        guard result == KERN_SUCCESS else {
            logger.error("無法監聽 \(notification, privacy: .public)：\(Diagnostics.code(result), privacy: .public)")
            return nil
        }
        iterators.append(iterator)
        return iterator
    }

    // iterator 一定要讀到底，否則 IOKit 不會再送下一次通知。
    private func added(_ iterator: io_iterator_t) {
        drain(iterator) { service, id in devices[id] = HIDDeviceInfo(service: service, registryID: id) }
    }

    private func removed(_ iterator: io_iterator_t) {
        drain(iterator) { _, id in devices[id] = nil }
    }

    private func drain(_ iterator: io_iterator_t, _ body: (io_service_t, UInt64) -> Void) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            if IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS { body(service, id) }
        }
        onChange?()
    }
}

extension HIDDeviceInfo {
    init(service: io_service_t, registryID: UInt64) {
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        func int(_ value: Any?) -> Int? { (value as? NSNumber)?.intValue }

        var usages: Set<HIDUsage> = []
        if let page = int(property(kIOHIDPrimaryUsagePageKey)), let usage = int(property(kIOHIDPrimaryUsageKey)) {
            usages.insert(HIDUsage(page: page, usage: usage))
        }
        for pair in property(kIOHIDDeviceUsagePairsKey) as? [[String: Any]] ?? [] {
            if let page = int(pair[kIOHIDDeviceUsagePageKey]), let usage = int(pair[kIOHIDDeviceUsageKey]) {
                usages.insert(HIDUsage(page: page, usage: usage))
            }
        }

        self.init(
            registryID: registryID,
            vendorID: int(property(kIOHIDVendorIDKey)) ?? 0,
            productID: int(property(kIOHIDProductIDKey)) ?? 0,
            product: property(kIOHIDProductKey) as? String ?? "",
            transport: property(kIOHIDTransportKey) as? String ?? "",
            builtInFlag: (property(kIOHIDBuiltInKey) as? NSNumber)?.boolValue ?? false,
            usages: usages
        )
    }
}
