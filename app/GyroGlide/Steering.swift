import Foundation

/// Where the thumb rests on the control surface.
enum ControlZone: Equatable {
    /// Phone motion turns the model.
    case rotate
    /// Phone motion slides the model in the screen plane.
    case pan
}

/// How phone motion becomes rotation (plans/IPHONE_CONTROL_UX.md, Phase 2).
enum SteeringMode: String, CaseIterable, Identifiable {
    /// Mode A: the model turns the way the phone turns.
    case grab
    /// Mode B: the tilt away from the touch-down pose sets the speed.
    case tilt

    var id: String { rawValue }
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

    var counts: Counts {
        (Self.count(rx), Self.count(ry), Self.count(rz), Self.count(x), Self.count(y), Self.count(z))
    }

    private static func count(_ v: Double) -> Int16 {
        guard v.isFinite else { return 0 }
        return Int16(max(-limit, min(limit, v.rounded())))
    }
}

/// What the touch surface reports, read by the send timer.
struct TouchSnapshot: Equatable {
    var zone: ControlZone = .rotate
    /// True while two fingers pinch; phone motion is then ignored.
    var pinching = false
    /// Natural log of the pinch scale, summed over every pinch of the grab.
    var pinchLogScale = 0.0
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

/// Turns motion samples and touch state into one frame's speeds: the
/// selected rotation mode in the rotate and pan zones, pinch as zoom.
///
/// Settings are changed only while no grab is running; the send timer
/// reads them from its own queue.
final class Steering {
    var mode: SteeringMode = .grab
    let grab = MotionMapper()
    let tilt = TiltMapper()
    /// Zoom e-folds per e-fold of pinch scale.
    var pinchGain = 1.0
    /// Weight of the newest zoom speed in the exponential smoothing, 0…1.
    var zoomSmoothing = 0.5

    private var lastZone: ControlZone?
    private var lastPinchLogScale: Double?
    private var lastTime: TimeInterval?
    private var zoomSpeed = 0.0

    /// Starts a new grab.
    func reset() {
        grab.reset()
        tilt.reset()
        lastZone = nil
        lastPinchLogScale = nil
        lastTime = nil
        zoomSpeed = 0
    }

    /// The speeds for this frame. `now` is the send time in seconds.
    func axes(sample: MotionSample?, touch: TouchSnapshot, now: TimeInterval) -> WireAxes {
        if let lastZone, lastZone != touch.zone {
            grab.resetSmoothing()
            tilt.recenter()
        }
        lastZone = touch.zone

        // Both mappers see every sample, so the screen frame stays current
        // whichever mode is selected and while a pinch pauses the motion.
        var result = WireAxes.zero
        if let sample {
            let fromGrab = grab.map(sample, zone: touch.zone)
            let fromTilt = tilt.map(sample, zone: touch.zone)
            if !touch.pinching {
                result = mode == .grab ? fromGrab : fromTilt
            } else {
                tilt.recenter()
            }
        }
        result.z = zoom(touch, now: now)
        return result
    }

    private func zoom(_ touch: TouchSnapshot, now: TimeInterval) -> Double {
        defer {
            lastPinchLogScale = touch.pinchLogScale
            lastTime = now
        }
        var speed = 0.0
        if let lastLog = lastPinchLogScale, let lastTime, now > lastTime {
            speed = (touch.pinchLogScale - lastLog) / (now - lastTime) * pinchGain
        }
        zoomSpeed = zoomSpeed * (1 - zoomSmoothing) + speed * zoomSmoothing
        return zoomSpeed / WireAxes.eFoldsPerSecondPerCount
    }
}
