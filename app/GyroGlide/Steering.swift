import Foundation

/// Where the thumb lands on the control surface; fixed for the whole grab.
enum ControlZone: Equatable {
    /// Phone motion turns the model; a vertical finger drag zooms.
    case rotate
    /// A finger drag slides the model, like a trackpad.
    case pan
}

/// One frame's speeds in wire counts, before rounding (protocol v1, ADR 0004).
struct WireAxes: Equatable {
    var rx = 0.0, ry = 0.0, rz = 0.0
    var x = 0.0, y = 0.0, z = 0.0

    static let zero = WireAxes()

    /// One wire count of rotation, °/s.
    static let degreesPerSecondPerCount = 2.0
    /// One wire count of zoom, e-folds per second.
    static let eFoldsPerSecondPerCount = 0.01
    static let limit = 350.0

    typealias Counts = (rx: Int16, ry: Int16, rz: Int16, x: Int16, y: Int16, z: Int16)

    /// How fast the model turns, °/s, all three axes together.
    var rotationDegreesPerSecond: Double {
        (rx * rx + ry * ry + rz * rz).squareRoot() * Self.degreesPerSecondPerCount
    }

    var counts: Counts {
        (
            Self.count(rx), Self.count(ry), Self.count(rz), Self.count(x), Self.count(y),
            Self.count(z)
        )
    }

    private static func count(_ v: Double) -> Int16 {
        guard v.isFinite else { return 0 }
        return Int16(max(-limit, min(limit, v.rounded())))
    }
}

/// The model's latest turn speed, written by the send timer and read by
/// the haptics: a view swept past fast does not vibrate.
final class TurnSpeed: @unchecked Sendable {
    /// Above this turn speed, °/s, snapping stays silent.
    static let quietAbove = 150.0

    private let lock = NSLock()
    private var value = 0.0

    var degreesPerSecond: Double {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            value = newValue
        }
    }

    var isFast: Bool { degreesPerSecond > Self.quietAbove }
}

/// What the touch surface reports, read by the send timer.
struct TouchSnapshot: Equatable {
    var zone: ControlZone = .rotate
    /// The finger's travel since touch-down, points; y grows downward.
    var translation = SIMD2<Double>(0, 0)
}

/// The touch surface's state, written on the main thread and read by the
/// send timer's queue.
final class ControlInput: @unchecked Sendable {
    private let lock = NSLock()
    private var state = TouchSnapshot()

    func update(_ change: (inout TouchSnapshot) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        change(&state)
    }

    func snapshot() -> TouchSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return state
    }
}

/// Turns motion samples and touch state into one frame's speeds. In the
/// rotate zone phone motion turns the model (`MotionMapper`) and a vertical finger drag
/// zooms; in the pan zone the finger drag slides the model.
///
/// Settings are changed only while no grab is running; the send timer
/// reads them from its own queue.
final class Steering {
    let grab = MotionMapper()
    /// Percent of the visible height the model slides per point of finger travel.
    var panPercentPerPoint = 0.3
    /// Zoom e-folds per point of upward finger travel in the rotate zone.
    var zoomEFoldsPerPoint = 0.005
    /// Vertical finger travel in the rotate zone that does not zoom, points.
    var zoomDeadbandPoints = 12.0
    /// Weight of the newest finger speed in the exponential smoothing, 0…1.
    var fingerSmoothing = 0.5

    private var lastTranslation: SIMD2<Double>?
    private var lastTime: TimeInterval?
    private var fingerSpeed = SIMD2<Double>(0, 0)

    /// Starts a new grab.
    func reset() {
        grab.reset()
        lastTranslation = nil
        lastTime = nil
        fingerSpeed = .zero
    }

    /// The speeds for this frame. `now` is the send time in seconds.
    func axes(sample: MotionSample?, touch: TouchSnapshot, now: TimeInterval) -> WireAxes {
        let rotation = sample.map(grab.map) ?? .zero

        let finger = fingerVelocity(touch, now: now)  // points per second, y up
        var result = WireAxes.zero
        switch touch.zone {
        case .rotate:
            result = rotation
            result.z = finger.y * zoomEFoldsPerPoint / WireAxes.eFoldsPerSecondPerCount
        case .pan:
            // Wire pan counts are percent of the visible height per second.
            result.x = finger.x * panPercentPerPoint
            result.y = finger.y * panPercentPerPoint
        }
        return result
    }

    /// The finger's smoothed speed, points per second, with y pointing up.
    /// In the rotate zone only vertical travel beyond the deadband counts.
    private func fingerVelocity(_ touch: TouchSnapshot, now: TimeInterval) -> SIMD2<Double> {
        let travel = effectiveTravel(touch)
        defer {
            lastTranslation = travel
            lastTime = now
        }
        var speed = SIMD2<Double>(0, 0)
        if let last = lastTranslation, let lastTime, now > lastTime {
            speed = (travel - last) / (now - lastTime)
        }
        fingerSpeed = fingerSpeed * (1 - fingerSmoothing) + speed * fingerSmoothing
        return fingerSpeed
    }

    private func effectiveTravel(_ touch: TouchSnapshot) -> SIMD2<Double> {
        let up = SIMD2(touch.translation.x, -touch.translation.y)
        switch touch.zone {
        case .pan:
            return up
        case .rotate:
            let beyond = max(0, abs(up.y) - zoomDeadbandPoints)
            return SIMD2(0, up.y < 0 ? -beyond : beyond)
        }
    }
}
