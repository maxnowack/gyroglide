import CoreMotion
import Foundation
import Combine

/// Wraps CMMotionManager. Device motion runs at 60 Hz while started; the
/// sender reads the latest sample from its own timer.
final class MotionManager: ObservableObject {
    private let motion = CMMotionManager()

    @Published var isRunning = false

    func start() {
        guard motion.isDeviceMotionAvailable else {
            print("Gyroglide: Device motion not available")
            return
        }
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical)
        isRunning = true
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        isRunning = false
    }

    /// The latest sample, or nil before the first one arrives.
    func latestSample() -> MotionSample? {
        guard let d = motion.deviceMotion else { return nil }
        let r = d.rotationRate
        let g = d.gravity
        return MotionSample(
            rotationRate: SIMD3(r.x, r.y, r.z),
            gravity: SIMD3(g.x, g.y, g.z),
            timestamp: d.timestamp
        )
    }
}
