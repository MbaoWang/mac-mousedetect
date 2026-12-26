// swift-tools-version: 6.0
import PackageDescription

// 純判斷邏輯放在 MouseDetectCore（只依賴 Foundation，任何平台都能測試）；
// 需要 IOKit / AppKit 的部分放在 MouseDetect。
var targets: [Target] = [
    .target(name: "MouseDetectCore"),
    .testTarget(name: "MouseDetectCoreTests", dependencies: ["MouseDetectCore"]),
]

#if os(macOS)
targets += [
    .executableTarget(name: "MouseDetect", dependencies: ["MouseDetectCore"]),
    .testTarget(name: "MouseDetectTests", dependencies: ["MouseDetect", "MouseDetectCore"]),
]
#endif

let package = Package(
    name: "MouseDetect",
    platforms: [.macOS("26.0")],
    targets: targets
)
