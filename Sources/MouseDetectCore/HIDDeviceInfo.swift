import Foundation

public struct HIDUsage: Hashable, Sendable {
    public let page: Int
    public let usage: Int

    public init(page: Int, usage: Int) {
        self.page = page
        self.usage = usage
    }

    public static let pointer = HIDUsage(page: 0x01, usage: 0x01)
    public static let mouse = HIDUsage(page: 0x01, usage: 0x02)
    public static let keyboard = HIDUsage(page: 0x01, usage: 0x06)
    public static let keypad = HIDUsage(page: 0x01, usage: 0x07)
    public static let touchpad = HIDUsage(page: 0x0D, usage: 0x05)

    static let digitizerPage = 0x0D
}

/// 一個 HID 介面的描述。一個實體裝置（例如 2.4G 接收器）通常會有好幾個介面。
public struct HIDDeviceInfo: Equatable, Sendable {
    public let registryID: UInt64
    public let vendorID: Int
    public let productID: Int
    public let product: String
    public let transport: String
    public let builtInFlag: Bool
    public let usages: Set<HIDUsage>

    public init(
        registryID: UInt64,
        vendorID: Int,
        productID: Int,
        product: String,
        transport: String,
        builtInFlag: Bool,
        usages: Set<HIDUsage>
    ) {
        self.registryID = registryID
        self.vendorID = vendorID
        self.productID = productID
        self.product = product
        self.transport = transport
        self.builtInFlag = builtInFlag
        self.usages = usages
    }

    /// 不能用 VendorID 判斷：部分機型（如 M5 Max）的內建裝置 VendorID 會回報 0。
    public var isInternal: Bool {
        builtInFlag || ["SPI", "FIFO"].contains(transport.uppercased())
    }

    /// 可以安全獨佔的內建觸控板介面。
    ///
    /// 帶有鍵盤 usage 的介面一定要排除：獨佔它會讓內建鍵盤失效，而且核心會要求 root。
    public var isBuiltInTrackpad: Bool {
        isInternal && !hasKeyboardUsage && (hasPointerUsage || hasDigitizerUsage)
    }

    public var isExternalPointer: Bool {
        !isInternal && hasPointerUsage
    }

    /// 沒有使用者設定時，這個裝置是否應該觸發停用觸控板。
    ///
    /// 虛擬裝置（例如 Karabiner 的 VirtualHIDPointing）永遠存在，若當成滑鼠會讓觸控板
    /// 永久停用，所以只信任實體連線方式。外接觸控板不是滑鼠，也預設不觸發。
    public var triggersByDefault: Bool {
        isExternalPointer && hasPhysicalTransport && !isExternalTrackpad
    }

    /// 同一個實體裝置的多個介面會得到相同的 ID。
    public var deviceID: String {
        if vendorID == 0 && productID == 0 { return "name:\(product)" }
        return String(format: "%04x:%04x", vendorID, productID)
    }

    var hasKeyboardUsage: Bool {
        usages.contains(.keyboard) || usages.contains(.keypad)
    }

    var hasPointerUsage: Bool {
        usages.contains(.mouse) || usages.contains(.pointer)
    }

    var hasDigitizerUsage: Bool {
        usages.contains { $0.page == HIDUsage.digitizerPage }
    }

    var hasPhysicalTransport: Bool {
        let normalized = transport.lowercased()
        return normalized == "usb" || normalized.hasPrefix("bluetooth")
    }

    var isExternalTrackpad: Bool {
        // 藍牙名稱可以被使用者改掉，所以同時比對 Magic Trackpad 的 ProductID。
        let isApple = vendorID == 0x05AC || vendorID == 0x004C
        let magicTrackpadIDs: Set<Int> = [0x030E, 0x0265, 0x0324]
        return usages.contains(.touchpad)
            || product.localizedCaseInsensitiveContains("trackpad")
            || (isApple && magicTrackpadIDs.contains(productID))
    }
}
