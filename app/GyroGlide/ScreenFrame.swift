import Foundation

/// The screen's right, up and toward-viewer axes, in the phone's current
/// device coordinates.
///
/// Built from gravity and the direction the phone points at when the user
/// grabs (its top edge or its back, whichever is more horizontal), so the
/// meaning of each turn does not depend on how the phone is held or which
/// way the user faces. That direction is fixed in the room for the whole
/// grab and carried along with the gyro; re-deriving it from the pose would
/// flip it by 180° once the phone tips past 45° beyond upright.
struct ScreenFrame {
    struct Axes {
        let right: SIMD3<Double>
        let up: SIMD3<Double>
        let toward: SIMD3<Double>

        /// `v`'s components along right, up and toward.
        func components(_ v: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(v.dot(right), v.dot(up), v.dot(toward))
        }
    }

    /// A late sample never carries the pointing direction further than this.
    static let maxSampleInterval: TimeInterval = 0.1

    /// The grab's pointing direction in device coordinates, horizontal in the room.
    private var forward: SIMD3<Double>?
    private var lastTimestamp: TimeInterval?

    /// Forgets the grab; the next sample takes a new pointing direction.
    mutating func reset() {
        forward = nil
        lastTimestamp = nil
    }

    /// Advances the frame to `sample`; nil without gravity.
    mutating func update(_ sample: MotionSample) -> Axes? {
        let gravityLength = sample.gravity.length
        guard gravityLength > 0.1 else { return nil }
        let up = -sample.gravity / gravityLength
        let w = sample.rotationRate

        var direction: SIMD3<Double>
        if let previous = forward, let last = lastTimestamp {
            // A direction fixed in the room turns the other way in device
            // coordinates: d/dt v = -ω × v.
            let dt = min(max(sample.timestamp - last, 0), Self.maxSampleInterval)
            direction = Self.horizontal(previous - w.cross(previous) * dt, up)
        } else {
            direction = Self.grabDirection(up)
        }
        lastTimestamp = sample.timestamp
        guard direction.length > 1e-6 else { return nil }
        direction /= direction.length
        forward = direction

        return Axes(right: direction.cross(up), up: up, toward: -direction)
    }

    /// Where the phone points when grabbed, horizontal in the room.
    static func grabDirection(_ up: SIMD3<Double>) -> SIMD3<Double> {
        // Held flat, the top edge (+y) points at the monitor; held upright,
        // the back (-z) does. Their horizontal parts add up in between.
        let pointing = horizontal(SIMD3(0, 1, 0), up) + horizontal(SIMD3(0, 0, -1), up)
        if pointing.length > 0.2 { return pointing }
        // Tipped so far that both cancel: the phone's x axis is then nearly
        // horizontal and is the screen's right.
        return up.cross(horizontal(SIMD3(1, 0, 0), up))
    }

    static func horizontal(_ v: SIMD3<Double>, _ up: SIMD3<Double>) -> SIMD3<Double> {
        v - up * v.dot(up)
    }
}
