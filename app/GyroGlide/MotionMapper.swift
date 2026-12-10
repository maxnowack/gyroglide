import Foundation

/// Grab and turn: while the user holds the control surface, the model turns
/// the way the phone turns, as protocol v1 screen-space speeds
/// (docs/adr/0004-motion-frames-carry-screen-space-velocities.md).
///
/// The phone's rotation rate is expressed in a frame built from gravity and
/// the direction the phone points at (its top edge or its back, whichever
/// is more horizontal), so the meaning of each turn does not depend on how
/// the phone is held or which way the user faces.
final class MotionMapper {
    /// Model degrees per phone degree.
    var gain: Double = 2.0
    /// Phone rotation slower than this per axis (°/s) is hand tremor, not intent.
    var deadzoneDegreesPerSecond: Double = 1.5
    /// Weight of the newest sample in the exponential smoothing, 0…1.
    var smoothing: Double = 0.5

    /// One wire count of rotation (ADR 0004).
    static let degreesPerSecondPerCount: Double = 2.0

    typealias Axes = (rx: Int16, ry: Int16, rz: Int16, x: Int16, y: Int16, z: Int16)

    private var smoothed = SIMD3<Double>(repeating: 0)
    private var lastForward: SIMD3<Double>?

    func reset() {
        smoothed = SIMD3(repeating: 0)
        lastForward = nil
    }

    func map(_ sample: MotionManager.Sample) -> Axes {
        guard let screen = screenRate(sample) else { return (0, 0, 0, 0, 0, 0) }
        let degrees = screen * (180.0 / .pi)
        let gated = SIMD3(
            abs(degrees.x) < deadzoneDegreesPerSecond ? 0 : degrees.x,
            abs(degrees.y) < deadzoneDegreesPerSecond ? 0 : degrees.y,
            abs(degrees.z) < deadzoneDegreesPerSecond ? 0 : degrees.z
        )
        smoothed = smoothed * (1 - smoothing) + gated * smoothing
        let counts = smoothed * gain / Self.degreesPerSecondPerCount
        return (count(counts.x), count(counts.y), count(counts.z), 0, 0, 0)
    }

    /// The phone's rotation rate about the screen's right, up and toward-viewer
    /// axes, rad/s, or nil while the pointing direction is undefined.
    func screenRate(_ sample: MotionManager.Sample) -> SIMD3<Double>? {
        let gravityLength = length(sample.gravity)
        guard gravityLength > 0.1 else { return nil }
        let up = -sample.gravity / gravityLength

        // Held flat, the top edge (+y) points at the monitor; held upright,
        // the back (-z) does. Their horizontal parts add up in between.
        let pointing = horizontal(SIMD3(0, 1, 0), up) + horizontal(SIMD3(0, 0, -1), up)
        var forward = lastForward
        if length(pointing) > 0.2 {
            forward = pointing / length(pointing)
        }
        guard let forward else { return nil }
        lastForward = forward

        let right = cross(forward, up)
        let toward = -forward
        let w = sample.rotationRate
        return SIMD3(dot(w, right), dot(w, up), dot(w, toward))
    }

    private func horizontal(_ v: SIMD3<Double>, _ up: SIMD3<Double>) -> SIMD3<Double> {
        v - up * dot(v, up)
    }

    private func count(_ v: Double) -> Int16 {
        Int16(max(-350, min(350, v.rounded())))
    }
}

private func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    (a * b).sum()
}

private func length(_ v: SIMD3<Double>) -> Double {
    dot(v, v).squareRoot()
}

private func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x
    )
}
