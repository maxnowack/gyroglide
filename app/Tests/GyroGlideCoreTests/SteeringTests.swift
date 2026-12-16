import XCTest

@testable import GyroGlideCore

/// The phone held flat, top edge at the monitor: device x is the screen's
/// right, device y points away from the user, device z is up.
private let flatGravity = SIMD3<Double>(0, 0, -1)
private let degree = Double.pi / 180

private func sample(_ rate: SIMD3<Double>, gravity: SIMD3<Double> = flatGravity, at t: Double)
    -> MotionSample
{
    MotionSample(rotationRate: rate, gravity: gravity, timestamp: t)
}

/// Feeds a constant rotation rate (device frame) for `seconds` at 100 Hz,
/// with gravity turning along, and returns the last frame's speeds.
private func drive(
    _ steering: Steering, rate: SIMD3<Double>, seconds: Double,
    touch: TouchSnapshot = TouchSnapshot()
) -> WireAxes {
    var gravity = flatGravity
    var result = WireAxes.zero
    let dt = 0.01
    for i in 0..<Int(seconds / dt) {
        let t = Double(i) * dt
        result = steering.axes(sample: sample(rate, gravity: gravity, at: t), touch: touch, now: t)
        // A direction fixed in the room turns by -ω × v in device coordinates.
        gravity -= rate.cross(gravity) * dt
        gravity /= gravity.length
    }
    return result
}

final class GrabModeTests: XCTestCase {
    func testTurningThePhoneTurnsTheModelTheSameWayAtTwiceTheAngle() {
        let s = Steering()
        // Turning left about the room's vertical at 30 °/s.
        let r = drive(s, rate: SIMD3(0, 0, 30 * degree), seconds: 0.5)
        XCTAssertEqual(r.ry, 30, accuracy: 0.5)  // 60 °/s = 30 counts
        XCTAssertEqual(r.rx, 0, accuracy: 0.5)
        XCTAssertEqual(r.x, 0)
    }

    func testTippingTheTopUpIsPositiveRx() {
        let r = drive(Steering(), rate: SIMD3(20 * degree, 0, 0), seconds: 0.5)
        XCTAssertEqual(r.rx, 20, accuracy: 0.5)
    }

    func testStillPhoneInsideTheDeadzoneSendsNothing() {
        let r = drive(Steering(), rate: SIMD3(1 * degree, 0, 0), seconds: 0.5)
        XCTAssertEqual(r, WireAxes.zero)
    }

    func testPhoneMotionDoesNothingInThePanZone() {
        var touch = TouchSnapshot()
        touch.zone = .pan
        let r = drive(Steering(), rate: SIMD3(0, 0, 30 * degree), seconds: 0.5, touch: touch)
        XCTAssertEqual(r, WireAxes.zero)
    }
}

/// Drags the finger at a constant speed (points per second, UIKit's y
/// down) for one second at 100 Hz and returns the last frame's speeds.
private func drag(_ steering: Steering, zone: ControlZone, velocity: SIMD2<Double>) -> WireAxes {
    var touch = TouchSnapshot()
    touch.zone = zone
    var last = WireAxes.zero
    for i in 0...100 {
        let t = Double(i) * 0.01
        touch.translation = velocity * t
        last = steering.axes(sample: nil, touch: touch, now: t)
    }
    return last
}

final class FingerTests: XCTestCase {
    func testPanZoneDragRightSlidesTheModelRight() {
        let r = drag(Steering(), zone: .pan, velocity: SIMD2(100, 0))
        XCTAssertEqual(r.x, 30, accuracy: 0.5)  // 100 pt/s × 0.3 %/pt
        XCTAssertEqual(r.y, 0)
        XCTAssertEqual(r.z, 0)
    }

    func testPanZoneDragUpSlidesTheModelUp() {
        let r = drag(Steering(), zone: .pan, velocity: SIMD2(0, -100))
        XCTAssertEqual(r.y, 30, accuracy: 0.5)
    }

    func testRotateZoneDragUpZoomsIn() {
        let r = drag(Steering(), zone: .rotate, velocity: SIMD2(0, -100))
        XCTAssertEqual(r.z, 50, accuracy: 0.5)  // 100 pt/s × 0.005 e-folds/pt / 0.01
        XCTAssertEqual(r.x, 0)
    }

    func testRotateZoneDragDownZoomsOut() {
        XCTAssertLessThan(drag(Steering(), zone: .rotate, velocity: SIMD2(0, 100)).z, 0)
    }

    func testRotateZoneIgnoresSidewaysDriftAndSmallVerticalDrift() {
        XCTAssertEqual(drag(Steering(), zone: .rotate, velocity: SIMD2(200, 0)), WireAxes.zero)
        // 10 points in one second stays inside the 12-point deadband.
        XCTAssertEqual(drag(Steering(), zone: .rotate, velocity: SIMD2(0, -10)), WireAxes.zero)
    }

    func testAStillFingerSendsNothing() {
        let s = Steering()
        var touch = TouchSnapshot()
        touch.zone = .pan
        touch.translation = SIMD2(40, 40)
        _ = s.axes(sample: nil, touch: touch, now: 0)
        for i in 1...30 { _ = s.axes(sample: nil, touch: touch, now: Double(i) * 0.016) }
        XCTAssertEqual(s.axes(sample: nil, touch: touch, now: 0.5).x, 0, accuracy: 1e-6)
    }
}

final class WireAxesTests: XCTestCase {
    func testRotationSpeedCombinesTheAxesInDegreesPerSecond() {
        var a = WireAxes.zero
        a.rx = 30
        a.ry = 40
        a.x = 100  // pan and zoom are not turning
        XCTAssertEqual(a.rotationDegreesPerSecond, 100, accuracy: 1e-9)
    }

    func testTurnSpeedIsFastOnlyAboveTheQuietLimit() {
        let speed = TurnSpeed()
        speed.degreesPerSecond = TurnSpeed.quietAbove
        XCTAssertFalse(speed.isFast)
        speed.degreesPerSecond = TurnSpeed.quietAbove + 1
        XCTAssertTrue(speed.isFast)
    }

    func testCountsRoundAndClamp() {
        let c = WireAxes(rx: 1.6, ry: -999, rz: .nan, x: 350.4, y: -0.4, z: 0).counts
        XCTAssertEqual(c.rx, 2)
        XCTAssertEqual(c.ry, -350)
        XCTAssertEqual(c.rz, 0)
        XCTAssertEqual(c.x, 350)
        XCTAssertEqual(c.y, 0)
    }
}
