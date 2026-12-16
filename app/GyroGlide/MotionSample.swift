import Foundation

/// One device-motion sample, in the device's own frame. Plain values only,
/// so the steering logic that reads it stays free of CoreMotion and can be
/// tested on any platform.
struct MotionSample {
    /// Bias-corrected rotation rate, rad/s (right-hand rule about x, y, z).
    let rotationRate: SIMD3<Double>
    /// Gravity direction, in g; points toward the earth.
    let gravity: SIMD3<Double>
    /// Sample time, seconds since boot.
    let timestamp: TimeInterval
}

extension SIMD3 where Scalar == Double {
    func dot(_ other: Self) -> Double { (self * other).sum() }
    var length: Double { dot(self).squareRoot() }
    func cross(_ o: Self) -> Self {
        Self(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    }
}
