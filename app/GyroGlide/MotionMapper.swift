import Foundation

/// Mode A, grab and turn: while the user holds the control surface, the
/// model turns the way the phone turns (rotate zone), or slides the way the
/// phone points (pan zone), as protocol v1 screen-space speeds
/// (docs/adr/0004-motion-frames-carry-screen-space-velocities.md).
///
/// The phone's rotation rate is read in the screen's frame (`ScreenFrame`).
final class MotionMapper {
    /// Model degrees per phone degree.
    var gain: Double = 2.0
    /// Percent of the visible height the model slides per phone degree.
    var panGain: Double = 2.5
    /// Phone rotation slower than this per axis (°/s) is hand tremor, not intent.
    var deadzoneDegreesPerSecond: Double = 1.5
    /// Weight of the newest sample in the exponential smoothing, 0…1.
    var smoothing: Double = 0.5

    private var smoothed = SIMD3<Double>(repeating: 0)
    private var frame = ScreenFrame()

    /// Forgets the grab.
    func reset() {
        smoothed = SIMD3(repeating: 0)
        frame.reset()
    }

    /// Forgets the smoothed speed but keeps the grab, for a zone change.
    func resetSmoothing() {
        smoothed = SIMD3(repeating: 0)
    }

    /// Speeds in wire counts for the zone the thumb rests in.
    func map(_ sample: MotionSample, zone: ControlZone) -> WireAxes {
        guard let screen = screenRate(sample) else { return .zero }
        let degrees = screen * (180.0 / .pi)
        let gated = SIMD3(
            abs(degrees.x) < deadzoneDegreesPerSecond ? 0 : degrees.x,
            abs(degrees.y) < deadzoneDegreesPerSecond ? 0 : degrees.y,
            abs(degrees.z) < deadzoneDegreesPerSecond ? 0 : degrees.z
        )
        smoothed = smoothed * (1 - smoothing) + gated * smoothing
        switch zone {
        case .rotate:
            let counts = smoothed * gain / WireAxes.degreesPerSecondPerCount
            return WireAxes(rx: counts.x, ry: counts.y, rz: counts.z)
        case .pan:
            // Pointing right is a turn about the screen's up axis in the
            // negative sense; pointing up is a positive turn about its right axis.
            return WireAxes(x: -smoothed.y * panGain, y: smoothed.x * panGain)
        }
    }

    /// The phone's rotation rate about the screen's right, up and toward-viewer
    /// axes, rad/s, or nil without gravity.
    func screenRate(_ sample: MotionSample) -> SIMD3<Double>? {
        frame.update(sample)?.components(sample.rotationRate)
    }
}
