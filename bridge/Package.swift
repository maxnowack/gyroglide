// swift-tools-version: 5.9
// Tests for the Bridge's pure view logic and wire codecs, run on the Mac
// with `swift test` from bridge/. The sources are the Bridge's own files;
// nothing here ships.
import PackageDescription

let package = Package(
    name: "BridgeCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "BridgeCore",
            path: "GyroGlide Bridge",
            sources: [
                "ViewFeedback.swift",
                "ViewMath.swift",
                "ViewSnapper.swift",
                "ReceiverMessage.swift",
                "MotionFrame.swift",
                "ViewCoordinator.swift",
                "PluginInstaller.swift",
            ]
        ),
        .testTarget(
            name: "BridgeCoreTests", dependencies: ["BridgeCore"], path: "Tests/BridgeCoreTests"),
    ]
)
