import CoreMotion
import Foundation
import Combine

/// Wraps CMMotionManager. Device motion runs at 60 Hz while started; the
/// sender reads the latest sample from its own timer.
final class MotionManager: ObservableObject {
    /// One device-motion sample, in the device's own frame.
    struct Sample {
        /// Bias-corrected rotation rate, rad/s (right-hand rule about x, y, z).
        let rotationRate: SIMD3<Double>
        /// Gravity direction, in g; points toward the earth.
        let gravity: SIMD3<Double>
        /// Sample time, seconds since boot.
        let timestamp: TimeInterval
    }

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
    func latestSample() -> Sample? {
        guard let d = motion.deviceMotion else { return nil }
        let r = d.rotationRate
        let g = d.gravity
        return Sample(
            rotationRate: SIMD3(r.x, r.y, r.z),
            gravity: SIMD3(g.x, g.y, g.z),
            timestamp: d.timestamp
        )
    }
}
