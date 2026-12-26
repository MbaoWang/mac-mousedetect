import Foundation

/// 選單上的一個外接指標裝置（已把多個介面合併）。
public struct PointerDevice: Equatable, Sendable {
    public let id: String
    public let name: String
    /// 連著的時候是否要停用內建觸控板。
    public let triggersLock: Bool
}

/// 決定「現在該不該停用內建觸控板」。沒有副作用。
public struct LockPolicy: Equatable, Sendable {
    public var devices: [HIDDeviceInfo]
    /// 使用者對個別裝置的設定，key 是 `HIDDeviceInfo.deviceID`。
    public var overrides: [String: Bool]
    public var isPaused: Bool
    public var isAsleep: Bool
    /// 切換到其他使用者時為 true。要和睡眠分開記：在別人的工作階段中喚醒時，
    /// 背景的 App 不能把觸控板搶走。
    public var isSessionInactive: Bool

    public init(
        devices: [HIDDeviceInfo] = [],
        overrides: [String: Bool] = [:],
        isPaused: Bool = false,
        isAsleep: Bool = false,
        isSessionInactive: Bool = false
    ) {
        self.devices = devices
        self.overrides = overrides
        self.isPaused = isPaused
        self.isAsleep = isAsleep
        self.isSessionInactive = isSessionInactive
    }

    public var pointers: [PointerDevice] {
        Dictionary(grouping: devices.filter(\.isExternalPointer), by: \.deviceID)
            .map { id, interfaces in
                PointerDevice(
                    id: id,
                    name: interfaces.map(\.product).filter { !$0.isEmpty }.min() ?? "未命名裝置（\(id)）",
                    triggersLock: overrides[id] ?? interfaces.contains(where: \.triggersByDefault)
                )
            }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    public var activeMice: [PointerDevice] {
        pointers.filter(\.triggersLock)
    }

    public var builtInTrackpadIDs: Set<UInt64> {
        Set(devices.filter(\.isBuiltInTrackpad).map(\.registryID))
    }

    /// 應該被獨佔的介面；空集合代表觸控板應該可以使用。
    public var interfacesToSeize: Set<UInt64> {
        guard !isPaused, !isAsleep, !isSessionInactive, !activeMice.isEmpty else { return [] }
        return builtInTrackpadIDs
    }
}

public enum TrackpadStatus: Equatable, Sendable {
    case noBuiltInTrackpad
    case enabled
    case paused
    case disabled(mice: [String])
    case needsPermission
    case failed(code: Int32)

    static let notPermitted = Int32(bitPattern: 0xE000_02E2)

    /// - Parameters:
    ///   - held: 已成功獨佔的介面。
    ///   - failures: 獨佔失敗的介面與 IOReturn。
    public static func resolve(
        policy: LockPolicy,
        held: Set<UInt64>,
        failures: [UInt64: Int32]
    ) -> TrackpadStatus {
        if policy.builtInTrackpadIDs.isEmpty { return .noBuiltInTrackpad }
        if policy.isPaused { return .paused }
        if policy.interfacesToSeize.isEmpty { return .enabled }
        // 只要有任何一個介面沒拿到，就不能宣稱觸控板已停用。
        if failures.values.contains(notPermitted) { return .needsPermission }
        if let failure = failures.min(by: { $0.key < $1.key }) { return .failed(code: failure.value) }
        return held.isEmpty ? .enabled : .disabled(mice: policy.activeMice.map(\.name))
    }
}
