import Foundation
import MouseDetectCore

enum Diagnostics {
    /// 只列出內建裝置與外接指標裝置，不含序號。裝置名稱可能含有使用者的姓名。
    @MainActor
    static func report(devices: [HIDDeviceInfo], seizer: TrackpadSeizer? = nil) -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        var lines = [
            "MouseDetect \(version)",
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "輸入監控權限：\(InputMonitoring.isGranted ? "已允許" : "未允許")",
        ]
        if let seizer {
            lines.append("獨佔中：\(seizer.held.sorted().map(hex))")
            lines += seizer.failures.sorted { $0.key < $1.key }.map { "獨佔失敗：\(hex($0.key)) → \(code($0.value))" }
        }

        let relevant = devices.filter { $0.isInternal || $0.isExternalPointer }
        lines.append("HID 介面（另有 \(devices.count - relevant.count) 個無關的未列出）：")
        for device in relevant.sorted(by: { $0.registryID < $1.registryID }) {
            let usages = device.usages
                .sorted { ($0.page, $0.usage) < ($1.page, $1.usage) }
                .map { String(format: "%x/%x", $0.page, $0.usage) }
                .joined(separator: ",")
            var tags: [String] = []
            if device.isBuiltInTrackpad {
                tags.append("內建觸控板 probe=\(code(TrackpadSeizer.probe(device.registryID)))")
            }
            if device.isExternalPointer {
                tags.append("外接指標 預設觸發=\(device.triggersByDefault)")
            }
            lines.append(
                "  \(hex(device.registryID)) [\(device.transport)] \(device.deviceID)"
                    + " builtIn=\(device.builtInFlag) usages=\(usages) \"\(device.product)\" \(tags.joined(separator: " "))"
            )
        }
        return lines.joined(separator: "\n")
    }

    static func code(_ value: Int32) -> String {
        String(format: "0x%08x", UInt32(bitPattern: value))
    }

    private static func hex(_ id: UInt64) -> String {
        "0x" + String(id, radix: 16)
    }
}
