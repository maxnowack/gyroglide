import XCTest
import simd

@testable import BridgeCore

private let degree = Double.pi / 180

/// `pose` turned about the world's up axis by `degrees` (positive turns
/// the view direction from +Y toward -X, as the phone turning left does).
private func yawed(_ pose: ViewPose, _ degrees: Double) -> ViewPose {
    let q = simd_quatd(angle: degrees * degree, axis: [0, 0, 1])
    return ViewPose(forward: q.act(pose.forward), up: q.act(pose.up))
}

private func assertVec(
    _ a: SIMD3<Double>, _ b: SIMD3<Double>, file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertLessThan(simd_distance(a, b), 1e-9, "\(a) vs \(b)", file: file, line: line)
}

final class ViewMathTests: XCTestCase {
    func testEveryStandardViewIsUnitAndUpright() {
        for view in [ViewFeedback.View.front, .back, .left, .right, .top, .bottom, .isometric] {
            let p = ViewMath.standard(view)
            XCTAssertEqual(simd_length(p.forward), 1, accuracy: 1e-12, "\(view)")
            XCTAssertEqual(simd_length(p.up), 1, accuracy: 1e-12, "\(view)")
            XCTAssertEqual(simd_dot(p.forward, p.up), 0, accuracy: 1e-12, "\(view)")
        }
        assertVec(ViewMath.standard(.front).forward, [0, 1, 0])
        assertVec(ViewMath.standard(.top).forward, [0, 0, -1])
        assertVec(ViewMath.standard(.top).up, [0, 1, 0])
        XCTAssertGreaterThan(ViewMath.standard(.isometric).up.z, 0)
    }

    func testThereAreSixFacesAndEightIsometricCorners() {
        XCTAssertEqual(ViewMath.snapDirections.count, 14)
        XCTAssertEqual(ViewMath.snapDirections.filter { $0.view == .isometric }.count, 8)
    }

    func testLevelKeepsTheDirectionAndPutsTheWorldUpOnScreen() {
        let rolled = ViewPose(
            forward: simd_normalize(SIMD3(0, 1, -0.3)),
            up: simd_normalize(SIMD3(0.5, 0.3, 1)))
        let level = ViewMath.level(rolled)
        assertVec(level.forward, rolled.forward)
        XCTAssertEqual(level.up.x, 0, accuracy: 1e-12)
        XCTAssertEqual(simd_dot(level.forward, level.up), 0, accuracy: 1e-12)
        XCTAssertGreaterThan(level.up.z, 0)
    }

    func testLevelLookingStraightDownSquaresToAnAxis() {
        let down = ViewPose(forward: [0, 0, -1], up: simd_normalize(SIMD3(0.2, 1, 0)))
        assertVec(ViewMath.level(down).up, [0, 1, 0])
    }

    func testTheConeHoldsViewsWithinTheAngleOnly() {
        let front = ViewMath.standard(.front)
        XCTAssertEqual(ViewMath.nearestSnap(yawed(front, 5), within: 6)?.view, .front)
        XCTAssertNil(ViewMath.nearestSnap(yawed(front, 7), within: 6))
        let iso = ViewMath.standard(.isometric)
        XCTAssertEqual(ViewMath.nearestSnap(yawed(iso, 3), within: 6)?.view, .isometric)
    }

    func testSnappingLandsExactlyWithUpOnTheNearestAxis() {
        let near = yawed(ViewPose(forward: [0, 1, 0], up: simd_normalize(SIMD3(0.3, 0, 1))), 4)
        let landed = ViewMath.on(ViewMath.standard(.front).forward, from: near)
        assertVec(landed.forward, [0, 1, 0])
        assertVec(landed.up, [0, 0, 1])
    }
}

final class ViewSnapperTests: XCTestCase {
    private let front = ViewMath.standard(.front)

    /// Turns by `degrees` at `speed` °/s in 16 ms steps, observing each.
    private func sweep(
        _ snapper: inout ViewSnapper, from pose: ViewPose, by degrees: Double, speed: Double,
        at now: TimeInterval
    ) -> (pose: ViewPose, now: TimeInterval, reports: [ViewFeedback]) {
        let steps = max(1, Int((abs(degrees) / speed / 0.016).rounded(.up)))
        var pose = pose
        var now = now
        var reports: [ViewFeedback] = []
        for _ in 0..<steps {
            pose = yawed(pose, degrees / Double(steps))
            now += 0.016
            reports += snapper.observe(pose, at: now)
        }
        return (pose, now, reports)
    }

    /// Holds the pose still for `seconds` while frames keep arriving.
    private func hold(
        _ snapper: inout ViewSnapper, _ pose: ViewPose, for seconds: Double, at now: TimeInterval
    ) -> (now: TimeInterval, reports: [ViewFeedback]) {
        var now = now
        var reports: [ViewFeedback] = []
        let end = now + seconds
        while now < end {
            now += 0.016
            reports += snapper.observe(pose, at: now)
        }
        return (now, reports)
    }

    /// Starts 20° off front and turns to 2° off it at 60 °/s.
    private func approach(_ snapper: inout ViewSnapper) -> (pose: ViewPose, now: TimeInterval) {
        let start = yawed(front, 20)
        _ = snapper.observe(start, at: 0)
        let r = sweep(&snapper, from: start, by: -18, speed: 60, at: 0)
        XCTAssertEqual(r.reports, [], "no detent before the dwell")
        return (r.pose, r.now)
    }

    func testTheDetentComesOnlyAfterTheDwell() {
        var s = ViewSnapper()
        let (pose, now) = approach(&s)
        // The dwell runs from entering the 6° cone, about 70 ms before the
        // approach ends; a short further hold stays under it.
        XCTAssertEqual(hold(&s, pose, for: 0.03, at: now).reports, [])
        var t = ViewSnapper()
        let (pose2, now2) = approach(&t)
        XCTAssertEqual(
            hold(&t, pose2, for: ViewSnapper.dwell, at: now2).reports,
            [ViewFeedback(event: .detent, view: .front)])
    }

    func testAViewSweptPastFastGivesNoDetent() {
        var s = ViewSnapper()
        let start = yawed(front, 40)
        _ = s.observe(start, at: 0)
        XCTAssertEqual(sweep(&s, from: start, by: -80, speed: 200, at: 0).reports, [])
    }

    func testADriftInsideTheReleaseConeStillSnapsExactly() {
        var s = ViewSnapper()
        var (pose, now) = approach(&s)
        now = hold(&s, pose, for: 0.3, at: now).now
        let drift = sweep(&s, from: pose, by: 6, speed: 15, at: now)  // 8° off front
        XCTAssertEqual(drift.reports, [])
        pose = drift.pose
        let snap = s.streamEnded(at: pose)
        XCTAssertEqual(snap?.view, .front)
        assertVec(snap!.pose.forward, [0, 1, 0])
        assertVec(snap!.pose.up, [0, 0, 1])
        XCTAssertFalse(s.isStreaming)
    }

    func testLeavingTheReleaseConeReportsAnExitOnceAndNoSnap() {
        var s = ViewSnapper()
        var (pose, now) = approach(&s)
        now = hold(&s, pose, for: 0.3, at: now).now
        let away = sweep(&s, from: pose, by: 9, speed: 30, at: now)  // 11° off front
        XCTAssertEqual(away.reports, [ViewFeedback(event: .exit, view: .front)])
        pose = away.pose
        XCTAssertEqual(hold(&s, pose, for: 0.3, at: away.now).reports, [])
        XCTAssertNil(s.streamEnded(at: pose))
    }

    func testHoldingStillReportsTheDetentOnce() {
        var s = ViewSnapper()
        let (pose, now) = approach(&s)
        XCTAssertEqual(
            hold(&s, pose, for: 2, at: now).reports, [ViewFeedback(event: .detent, view: .front)])
    }

    func testAStreamStartingInsideAConeReportsNothingUntilItLeaves() {
        var s = ViewSnapper()
        let start = yawed(front, 2)
        _ = s.observe(start, at: 0)
        let r = sweep(&s, from: start, by: 2, speed: 10, at: 0)
        XCTAssertEqual(hold(&s, r.pose, for: 0.5, at: r.now).reports + r.reports, [])
        // Leaving and coming back arms it like any other approach.
        let out = sweep(&s, from: r.pose, by: 20, speed: 60, at: r.now)
        let back = sweep(&s, from: out.pose, by: -22, speed: 60, at: out.now)
        XCTAssertEqual(
            hold(&s, back.pose, for: 0.3, at: back.now).reports,
            [ViewFeedback(event: .detent, view: .front)])
    }

    func testStreamEndInsideAConeWithoutADetentStillSnaps() {
        var s = ViewSnapper()
        let (pose, _) = approach(&s)
        XCTAssertEqual(s.streamEnded(at: pose)?.view, .front)
    }

    func testStreamEndOutsideEveryConeDoesNotSnap() {
        var s = ViewSnapper()
        _ = s.observe(yawed(front, 30), at: 0)
        _ = s.observe(yawed(front, 31), at: 0.016)
        XCTAssertNil(s.streamEnded(at: yawed(front, 31)))
        var idle = ViewSnapper()
        XCTAssertNil(idle.streamEnded(at: front), "no stream, no snap")
    }
}

final class ReceiverMessageTests: XCTestCase {
    private func datagram(_ json: String) -> Data { Data(json.utf8) }

    func testOrientAndPoseRoundTrip() {
        let iso = ViewMath.standard(.isometric)
        let orient = ReceiverMessage.decodeOrient(ReceiverMessage.orient(iso))
        assertVec(orient!.forward, iso.forward)
        assertVec(orient!.up, iso.up)
        let pose = ReceiverMessage.decodePose(ReceiverMessage.encodePose(iso))
        assertVec(pose!.up, iso.up)
    }

    func testAPoseFromAPluginDecodes() {
        let pose = ReceiverMessage.decodePose(
            datagram(
                #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1,0],"up":[0,0,1]}"#))
        XCTAssertEqual(pose, ViewPose(forward: [0, 1, 0], up: [0, 0, 1]))
    }

    func testRefusals() {
        let bad = [
            // wrong type, magic, version
            #"{"magic":"GYROGLIDE","version":1,"type":"orient","forward":[0,1,0],"up":[0,0,1]}"#,
            #"{"magic":"OTHER","version":1,"type":"pose","forward":[0,1,0],"up":[0,0,1]}"#,
            #"{"magic":"GYROGLIDE","version":2,"type":"pose","forward":[0,1,0],"up":[0,0,1]}"#,
            // not unit, not perpendicular, wrong length, not numbers
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,2,0],"up":[0,0,1]}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1,0],"up":[0,1,0]}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1],"up":[0,0,1]}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":["0",1,0],"up":[0,0,1]}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1e400,0],"up":[0,0,1]}"#,
            // missing field, garbage
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1,0]}"#,
            "garbage",
        ]
        for json in bad {
            XCTAssertNil(ReceiverMessage.decodePose(datagram(json)), json)
        }
        let padded =
            #"{"magic":"GYROGLIDE","version":1,"type":"pose","forward":[0,1,0],"up":[0,0,1]}"#
            + String(repeating: " ", count: 512)
        XCTAssertNil(ReceiverMessage.decodePose(datagram(padded)), "oversized")
    }
}
