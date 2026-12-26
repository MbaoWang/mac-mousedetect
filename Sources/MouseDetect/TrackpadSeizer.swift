import Foundation
import IOKit
import IOKit.hid

/// 以 `kIOHIDOptionsTypeSeizeDevice` 獨佔 HID 介面，讓輸入到不了系統。
///
/// 獨佔綁在這個行程的核心連線上：App 正常結束、當掉或被強制結束時，
/// 核心都會自動釋放，觸控板不會卡在停用狀態。
@MainActor
final class TrackpadSeizer {
    private var devices: [UInt64: IOHIDDevice] = [:]
    private(set) var failures: [UInt64: IOReturn] = [:]

    var held: Set<UInt64> { Set(devices.keys) }

    /// 讓獨佔中的介面剛好等於 `target`。可以重複呼叫；先前失敗的會重試。
    func reconcile(to target: Set<UInt64>) {
        for (id, device) in devices where !target.contains(id) {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
            devices[id] = nil
        }

        failures = [:]
        for id in target where devices[id] == nil {
            let (result, device) = Self.open(id, options: kIOHIDOptionsTypeSeizeDevice)
            if let device, result == kIOReturnSuccess {
                devices[id] = device
            } else {
                failures[id] = result
            }
        }
    }

    /// 用獨立的連線試開介面。`kIOReturnExclusiveAccess` 代表它正被獨佔。
    static func probe(_ id: UInt64) -> IOReturn {
        let (result, device) = open(id, options: kIOHIDOptionsTypeNone)
        if let device, result == kIOReturnSuccess {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        return result
    }

    /// 每次都建立新的 IOHIDDevice：核心會忽略「已開啟的連線」上的獨佔要求，卻仍回報成功。
    private static func open(_ id: UInt64, options: Int) -> (IOReturn, IOHIDDevice?) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
        guard service != 0 else { return (kIOReturnNoDevice, nil) }
        defer { IOObjectRelease(service) }
        guard let device = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { return (kIOReturnNoResources, nil) }
        return (IOHIDDeviceOpen(device, IOOptionBits(options)), device)
    }
}
