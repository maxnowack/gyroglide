import Foundation

/// Grab and turn: while the user holds the control surface, the model turns
/// the way the phone turns, as protocol v1 screen-space speeds
/// (docs/adr/0004-motion-frames-carry-screen-space-velocities.md).
///
/// The phone's rotation rate is read in the screen's frame (`ScreenFrame`).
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
    private var frame = ScreenFrame()

    func reset() {
        smoothed = SIMD3(repeating: 0)
        frame.reset()
    }

    func map(_ sample: MotionSample) -> Axes {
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
    /// axes, rad/s, or nil without gravity.
    func screenRate(_ sample: MotionSample) -> SIMD3<Double>? {
        frame.update(sample)?.components(sample.rotationRate)
    }

    private func count(_ v: Double) -> Int16 {
        Int16(max(-350, min(350, v.rounded())))
    }
}
