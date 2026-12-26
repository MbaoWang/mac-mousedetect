import AppKit
import IOKit
import MouseDetectCore
import Testing
@testable import MouseDetect

private let isCI = ProcessInfo.processInfo.environment["CI"] != nil

/// 對真實的 HID 裝置操作核心。會短暫獨佔指標裝置，所以只在 CI 的虛擬機執行。
@MainActor
@Suite(.serialized, .enabled(if: isCI, "會短暫獨佔真實的指標裝置"))
struct TrackpadSeizerTests {
    private let watcher = HIDWatcher()
    private let seizer = TrackpadSeizer()

    init() {
        watcher.start()
    }

    private func device(where predicate: (HIDDeviceInfo) -> Bool) throws -> UInt64 {
        let match = watcher.devices.values.first(where: predicate)
        return try #require(match).registryID
    }

    @Test func seizeExcludesOthersUntilReleased() throws {
        let pointer = try device(where: \.isExternalPointer)
        #expect(TrackpadSeizer.probe(pointer) == kIOReturnSuccess)

        for _ in 1...2 {
            seizer.reconcile(to: [pointer])
            #expect(seizer.held == [pointer])
            #expect(seizer.failures.isEmpty)
            #expect(TrackpadSeizer.probe(pointer) == kIOReturnExclusiveAccess)
        }

        seizer.reconcile(to: [])
        #expect(seizer.held.isEmpty)
        #expect(TrackpadSeizer.probe(pointer) == kIOReturnSuccess)
    }

    /// 滑鼠會反覆插拔，所以同一個 seizer 必須能重複獨佔與釋放。
    @Test func canBeReacquiredRepeatedly() throws {
        let pointer = try device(where: \.isExternalPointer)
        for _ in 1...3 {
            seizer.reconcile(to: [pointer])
            #expect(TrackpadSeizer.probe(pointer) == kIOReturnExclusiveAccess)
            seizer.reconcile(to: [])
            #expect(TrackpadSeizer.probe(pointer) == kIOReturnSuccess)
        }
    }

    /// 這就是 `isBuiltInTrackpad` 必須排除鍵盤介面的原因。
    @Test func keyboardsCannotBeSeizedWithoutRoot() throws {
        let keyboard = try device { $0.usages == [.keyboard] }
        seizer.reconcile(to: [keyboard])
        #expect(seizer.held.isEmpty)
        #expect(seizer.failures == [keyboard: kIOReturnNotPrivileged])
    }

    @Test func missingDeviceIsReported() {
        seizer.reconcile(to: [.max])
        #expect(seizer.failures == [.max: kIOReturnNoDevice])
    }
}

@Suite struct StatusPresentationTests {
    @Test(arguments: [
        TrackpadStatus.noBuiltInTrackpad, .enabled, .paused, .disabled(mice: ["A"]), .needsPermission, .failed(code: -1),
    ])
    func symbolExists(status: TrackpadStatus) {
        #expect(NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil) != nil)
    }
}
