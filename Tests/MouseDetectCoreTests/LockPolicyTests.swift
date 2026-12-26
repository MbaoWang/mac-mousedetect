import Testing
@testable import MouseDetectCore

private func device(
    _ id: UInt64,
    vendor: Int = 0x046D,
    product: Int = 0xC52B,
    name: String = "USB Receiver",
    transport: String = "USB",
    builtIn: Bool = false,
    usages: Set<HIDUsage> = [.mouse, .pointer]
) -> HIDDeviceInfo {
    HIDDeviceInfo(
        registryID: id, vendorID: vendor, productID: product, product: name,
        transport: transport, builtInFlag: builtIn, usages: usages
    )
}

private let internalName = "Apple Internal Keyboard / Trackpad"
private let trackpad = device(1, vendor: 0, product: 0, name: internalName, transport: "FIFO")
private let keyboard = device(2, vendor: 0, product: 0, name: internalName, transport: "FIFO", usages: [.keyboard])
private let backlight = device(
    3, vendor: 0, product: 0, name: "Keyboard Backlight", transport: "FIFO",
    usages: [HIDUsage(page: 0xFF00, usage: 0x0F)]
)
private let builtIns = [trackpad, keyboard, backlight]
private let mouse = device(10)

@Suite struct ClassificationTests {
    @Test func onlyTheTrackpadInterfaceIsSeized() {
        #expect(LockPolicy(devices: builtIns).builtInTrackpadIDs == [1])
    }

    @Test func interfaceSharedWithKeyboardIsNeverSeized() {
        let combined = device(4, transport: "SPI", usages: [.mouse, .keyboard])
        #expect(!combined.isBuiltInTrackpad)
    }

    @Test func builtInFlagAloneMarksDeviceInternal() {
        let trackpad = device(5, transport: "SomethingNew", builtIn: true)
        #expect(trackpad.isBuiltInTrackpad)
        #expect(!trackpad.isExternalPointer)
    }

    @Test(arguments: ["USB", "Bluetooth", "Bluetooth Low Energy", "BluetoothLowEnergy"])
    func realMiceTrigger(transport: String) {
        #expect(device(10, transport: transport).triggersByDefault)
    }

    @Test(arguments: ["", "Virtual"])
    func virtualPointersAreListedButDoNotTrigger(transport: String) {
        let virtual = device(11, name: "Karabiner DriverKit VirtualHIDPointing", transport: transport)
        #expect(virtual.isExternalPointer)
        #expect(!virtual.triggersByDefault)
    }

    @Test func magicTrackpadDoesNotTriggerEvenWhenRenamed() {
        let magic = device(12, vendor: 0x004C, product: 0x0324, name: "小寶", transport: "Bluetooth")
        #expect(!magic.triggersByDefault)
    }

    @Test func magicMouseTriggers() {
        #expect(device(13, vendor: 0x004C, product: 0x0269, name: "Magic Mouse", transport: "Bluetooth").triggersByDefault)
    }

    @Test func plainKeyboardIsNotAPointer() {
        #expect(!device(14, usages: [.keyboard]).isExternalPointer)
    }
}

@Suite struct LockPolicyTests {
    @Test func locksOnlyWhileMouseIsConnected() {
        #expect(LockPolicy(devices: builtIns).interfacesToSeize.isEmpty)
        #expect(LockPolicy(devices: builtIns + [mouse]).interfacesToSeize == [1])
    }

    @Test func pauseReleases() {
        #expect(LockPolicy(devices: builtIns + [mouse], isPaused: true).interfacesToSeize.isEmpty)
    }

    @Test func wakingInAnotherUsersSessionDoesNotLock() {
        var policy = LockPolicy(devices: builtIns + [mouse])
        policy.isSessionInactive = true
        #expect(policy.interfacesToSeize.isEmpty)
        policy.isAsleep = true
        #expect(policy.interfacesToSeize.isEmpty)
        policy.isAsleep = false
        #expect(policy.interfacesToSeize.isEmpty)
        policy.isSessionInactive = false
        #expect(policy.interfacesToSeize == [1])
    }

    @Test func overridesWinInBothDirections() {
        let ignored = LockPolicy(devices: builtIns + [mouse], overrides: [mouse.deviceID: false])
        #expect(ignored.interfacesToSeize.isEmpty)

        let virtual = device(11, vendor: 0x16C0, product: 0x27DA, transport: "Virtual")
        let forced = LockPolicy(devices: builtIns + [virtual], overrides: [virtual.deviceID: true])
        #expect(forced.interfacesToSeize == [1])
    }

    @Test func compositeDongleIsListedOnce() {
        let dongle = [mouse, device(20, usages: [.keyboard]), device(21, usages: [.pointer])]
        #expect(LockPolicy(devices: builtIns + dongle).pointers.map(\.id) == ["046d:c52b"])
    }

    @Test func secondMouseKeepsTheLock() {
        let other = device(30, product: 0xB034, name: "MX Master 3S", transport: "Bluetooth Low Energy")
        #expect(LockPolicy(devices: builtIns + [other]).interfacesToSeize == [1])
        #expect(LockPolicy(devices: builtIns + [mouse, other]).activeMice.map(\.name) == ["MX Master 3S", "USB Receiver"])
    }
}

@Suite struct StatusTests {
    private let locked = LockPolicy(devices: builtIns + [mouse])

    @Test func reportsDisabledOnlyWhenEverythingIsHeld() {
        #expect(TrackpadStatus.resolve(policy: locked, held: [1], failures: [:]) == .disabled(mice: ["USB Receiver"]))
        #expect(TrackpadStatus.resolve(policy: locked, held: [1], failures: [9: -1]) == .failed(code: -1))
        #expect(TrackpadStatus.resolve(policy: locked, held: [], failures: [:]) == .enabled)
    }

    @Test func permissionProblemIsDistinguished() {
        let failures: [UInt64: Int32] = [1: TrackpadStatus.notPermitted]
        #expect(TrackpadStatus.resolve(policy: locked, held: [], failures: failures) == .needsPermission)
    }

    @Test func idleStates() {
        #expect(TrackpadStatus.resolve(policy: LockPolicy(devices: builtIns), held: [], failures: [:]) == .enabled)
        #expect(TrackpadStatus.resolve(policy: LockPolicy(devices: [mouse]), held: [], failures: [:]) == .noBuiltInTrackpad)
        let paused = LockPolicy(devices: builtIns + [mouse], isPaused: true)
        #expect(TrackpadStatus.resolve(policy: paused, held: [], failures: [:]) == .paused)
    }
}
