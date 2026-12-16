// swift-tools-version: 5.9
// Tests for the App's pure steering code, run on the Mac with `swift test`
// from app/. The sources are the App's own files; nothing here ships.
import PackageDescription

let package = Package(
    name: "GyroGlideCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "GyroGlideCore",
            path: "GyroGlide",
            sources: [
                "MotionSample.swift",
                "ScreenFrame.swift",
                "MotionMapper.swift",
                "TiltMapper.swift",
                "Steering.swift",
                "MotionFrame.swift",
                "ViewFeedback.swift",
            ]
        ),
        .testTarget(name: "GyroGlideCoreTests", dependencies: ["GyroGlideCore"], path: "Tests/GyroGlideCoreTests"),
    ]
)
