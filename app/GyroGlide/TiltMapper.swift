import Foundation
import simd

/// Mode B, tilt for speed, the way a 3D mouse works: touch-down takes the
/// phone's pose as neutral, and the tilt away from it, per screen axis,
/// after a deadzone and a progressive curve, sets the speed. Holding a tilt
/// keeps the model moving; returning to neutral or lifting stops it.
///
/// The tilt is the phone's rotation since neutral, integrated from the gyro.
/// A rotation vector has the same coordinates in the neutral and the current
/// device frame, so it is read directly in the current `ScreenFrame`.
final class TiltMapper {
    /// Rotation speed at full tilt, °/s.
    var maxDegreesPerSecond: Double = 120
    /// Tilt per axis that does nothing, degrees.
    var deadzoneDegrees: Double = 5
    /// Exponent of the speed curve: 1 is linear, higher is finer near neutral.
    var curve: Double = 2.0
    /// Tilt beyond the deadzone that reaches full speed, degrees.
    var fullTiltDegrees: Double = 30
    /// Pan speed at full tilt, percent of the visible height per second.
    var maxPanPercentPerSecond: Double = 100

    private var frame = ScreenFrame()
    /// Rotation from the neutral pose to the current one, in device coordinates.
    private var tilt = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
    private var lastTimestamp: TimeInterval?

    /// Forgets the grab.
    func reset() {
        frame.reset()
        recenter()
    }

    /// Takes the current pose as neutral, for a zone change.
    func recenter() {
        tilt = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
        lastTimestamp = nil
    }

    /// Speeds in wire counts for the zone the thumb rests in.
    func map(_ sample: MotionSample, zone: ControlZone) -> WireAxes {
        integrate(sample)
        guard let axes = frame.update(sample) else { return .zero }
        let degrees = axes.components(rotationVector) * (180.0 / .pi)
        let level = SIMD3(speedLevel(degrees.x), speedLevel(degrees.y), speedLevel(degrees.z))
        switch zone {
        case .rotate:
            let counts = level * maxDegreesPerSecond / WireAxes.degreesPerSecondPerCount
            return WireAxes(rx: counts.x, ry: counts.y, rz: counts.z)
        case .pan:
            // Same senses as MotionMapper's pan: tilt right slides right, tilt up slides up.
            return WireAxes(x: -level.y * maxPanPercentPerSecond, y: level.x * maxPanPercentPerSecond)
        }
    }

    /// The tilt since neutral as axis × angle, radians, device coordinates.
    var rotationVector: SIMD3<Double> {
        let q = tilt.real < 0 ? simd_quatd(vector: -tilt.vector) : tilt
        let angle = q.angle
        return angle < 1e-9 ? .zero : q.axis * angle
    }

    /// Signed speed 0…1 for one axis's tilt in degrees.
    func speedLevel(_ degrees: Double) -> Double {
        let beyond = abs(degrees) - deadzoneDegrees
        guard beyond > 0 else { return 0 }
        let level = pow(min(1, beyond / fullTiltDegrees), curve)
        return degrees < 0 ? -level : level
    }

    private func integrate(_ sample: MotionSample) {
        defer { lastTimestamp = sample.timestamp }
        guard let last = lastTimestamp else { return }
        let dt = min(max(sample.timestamp - last, 0), ScreenFrame.maxSampleInterval)
        let w = sample.rotationRate
        let angle = w.length * dt
        guard angle > 0 else { return }
        // Body rates: the step is applied in the current device frame.
        tilt = (tilt * simd_quatd(angle: angle, axis: w / w.length)).normalized
    }
}
