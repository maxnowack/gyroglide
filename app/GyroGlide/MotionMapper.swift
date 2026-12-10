import Foundation

/// Maps CoreMotion attitude/acceleration to Gyroglide axis values (-350..+350).
final class MotionMapper {
    var rotationGain: Double = 180.0
    var translationGain: Double = 220.0
    var zoomGain: Double = 180.0
    var smoothAlpha: Double = 0.35
    var deadzone: Double = 0.03

    private var smRX: Double = 0
    private var smRY: Double = 0
    private var smRZ: Double = 0
    private var smX: Double = 0
    private var smY: Double = 0
    private var smZ: Double = 0

    func reset() {
        smRX = 0; smRY = 0; smRZ = 0
        smX = 0; smY = 0; smZ = 0
    }

    typealias Axes = (rx: Int16, ry: Int16, rz: Int16, x: Int16, y: Int16, z: Int16)

    func map(roll: Double, pitch: Double, yaw: Double,
             accelX: Double, accelY: Double, accelZ: Double,
             useAccel: Bool) -> Axes {
        let rawRX = roll * rotationGain / .pi
        let rawRY = pitch * rotationGain / .pi
        let rawRZ = yaw * rotationGain / .pi

        smRX = smooth(smRX, rawRX, smoothAlpha, dz: deadzone * rotationGain / .pi)
        smRY = smooth(smRY, rawRY, smoothAlpha, dz: deadzone * rotationGain / .pi)
        smRZ = smooth(smRZ, rawRZ, smoothAlpha, dz: deadzone * rotationGain / .pi)

        let rx = clampToAxis(smRX)
        let ry = clampToAxis(smRY)
        let rz = clampToAxis(smRZ)

        var tx: Int16 = 0, ty: Int16 = 0, tz: Int16 = 0
        if useAccel {
            smX = smooth(smX, accelX * translationGain, smoothAlpha, dz: deadzone * translationGain)
            smY = smooth(smY, accelY * translationGain, smoothAlpha, dz: deadzone * translationGain)
            smZ = smooth(smZ, accelZ * zoomGain, smoothAlpha, dz: deadzone * zoomGain)
            tx = clampToAxis(smX)
            ty = clampToAxis(smY)
            tz = clampToAxis(smZ)
        }

        return (rx, ry, rz, tx, ty, tz)
    }

    private func smooth(_ prev: Double, _ raw: Double, _ alpha: Double, dz: Double) -> Double {
        let v = abs(raw) < dz ? 0 : raw
        // Detect angular wrap: if the raw value jumped by more than half the
        // rotation range (~180°), it means the attitude crossed the -π/+π
        // boundary. Skip smoothing to avoid an artificial easing through 0°.
        let diff = v - prev
        if diff > 180 || diff < -180 {
            return v
        }
        return prev * (1 - alpha) + v * alpha
    }

    private func clampToAxis(_ v: Double) -> Int16 {
        let clamped = max(-350, min(350, v.rounded()))
        return Int16(clamped)
    }
}
