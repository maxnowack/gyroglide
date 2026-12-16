import XCTest
import simd

@testable import BridgeCore

private let freecad: UInt16 = 55732
private let rhino: UInt16 = 55733
private let front = ViewMath.standard(.front)

private func turned(_ pose: ViewPose, _ degrees: Double) -> ViewPose {
    let q = simd_quatd(angle: degrees * .pi / 180, axis: [0, 0, 1])
    return ViewPose(forward: q.act(pose.forward), up: q.act(pose.up))
}

private func frame(rx: Int16 = 0, buttons: UInt32 = 0) -> MotionFrame {
    MotionFrame.create(sequence: 0, source: "iphone", rx: rx, buttons: buttons)
}

private func feedback(_ outputs: [ViewCoordinator.Output]) -> [ViewFeedback] {
    outputs.compactMap { if case .feedback(let f) = $0 { f } else { nil } }
}

private func orients(_ outputs: [ViewCoordinator.Output]) -> [(UInt16, ViewPose)] {
    outputs.compactMap { if case .orient(let port, let pose) = $0 { (port, pose) } else { nil } }
}

final class ViewCoordinatorTests: XCTestCase {
    func testAViewCommandOrientsEveryKnownReceiverAndIsNotForwarded() {
        var c = ViewCoordinator()
        c.pose(turned(front, 40), from: freecad)
        c.pose(turned(front, -70), from: rhino)
        let top = ViewCommandBit.top
        let (forward, outputs) = c.frame(frame(buttons: top | 1), at: 0)
        XCTAssertEqual(forward.buttons, 1, "fit all passes, the view bit does not")
        let sent = orients(outputs)
        XCTAssertEqual(sent.map(\.0), [freecad, rhino])
        XCTAssertTrue(sent.allSatisfy { $0.1 == ViewMath.standard(.top) })
        // Held, the bit does not fire again.
        XCTAssertTrue(c.frame(frame(buttons: top), at: 0.016).outputs.isEmpty)
    }

    func testLevelKeepsEachReceiversDirection() {
        var c = ViewCoordinator()
        let tilted = ViewPose(forward: [0, 1, 0], up: simd_normalize(SIMD3(0.3, 0, 1)))
        c.pose(tilted, from: freecad)
        let sent = orients(c.frame(frame(buttons: ViewCommandBit.level), at: 0).outputs)
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent[0].1, ViewMath.level(tilted))
    }

    func testAReceiverWithoutAPoseGetsNothing() {
        var c = ViewCoordinator()
        XCTAssertTrue(c.frame(frame(buttons: ViewCommandBit.top), at: 0).outputs.isEmpty)
    }

    func testACommandFrameStartsNoStream() {
        var c = ViewCoordinator()
        c.pose(turned(front, 20), from: freecad)
        _ = c.frame(frame(buttons: ViewCommandBit.front), at: 0)
        c.pose(front, from: freecad)  // the orient landed
        for i in 1...20 {
            XCTAssertTrue(feedback(c.frame(frame(), at: Double(i) * 0.016).outputs).isEmpty)
        }
        XCTAssertTrue(c.tick(at: 2).isEmpty, "no snap, no snapped report")
    }

    /// Turns from 30° off front onto front, holds `hold` seconds, then stops;
    /// returns everything the coordinator sent.
    private func approach(hold: Double, endOffset: Double = 0) -> [ViewCoordinator.Output] {
        var c = ViewCoordinator()
        var outputs: [ViewCoordinator.Output] = []
        var t = 0.0
        var angle = 30.0
        while angle > 0 {
            c.pose(turned(front, angle), from: freecad)
            outputs += c.frame(frame(rx: 20), at: t).outputs
            angle -= 1
            t += 0.016
        }
        c.pose(turned(front, endOffset), from: freecad)
        let until = t + hold
        while t < until {
            outputs += c.frame(frame(), at: t).outputs
            t += 0.016
        }
        outputs += c.tick(at: t + 0.01)
        XCTAssertTrue(c.isStreaming, "not ended before the gap")
        outputs += c.tick(at: t + ViewCoordinator.streamGap + 0.01)
        XCTAssertFalse(c.isStreaming)
        return outputs
    }

    func testHoldingAtAViewGivesOneDetentAndASnapOnRelease() {
        let outputs = approach(hold: 0.5, endOffset: 2)
        XCTAssertEqual(
            feedback(outputs),
            [
                ViewFeedback(event: .detent, view: .front),
                ViewFeedback(event: .snapped, view: .front),
            ])
        let snap = orients(outputs)
        XCTAssertEqual(snap.count, 1)
        XCTAssertLessThan(simd_distance(snap[0].1.forward, front.forward), 1e-9)
    }

    func testSweepingPastAViewIsSilent() {
        var c = ViewCoordinator()
        var outputs: [ViewCoordinator.Output] = []
        var t = 0.0
        for angle in stride(from: 30.0, through: -30.0, by: -3.0) {
            c.pose(turned(front, angle), from: freecad)
            outputs += c.frame(frame(rx: 60), at: t).outputs
            t += 0.016
        }
        outputs += c.tick(at: t + 1)
        XCTAssertTrue(outputs.isEmpty, "\(outputs)")
    }

    func testEachReceiverSnapsOnItsOwnView() {
        var c = ViewCoordinator()
        c.pose(turned(front, 30), from: freecad)
        c.pose(turned(front, 3), from: rhino)
        _ = c.frame(frame(rx: 20), at: 0)
        c.pose(turned(front, 3), from: freecad)  // now near front too
        c.pose(turned(front, 30), from: rhino)  // far away
        _ = c.frame(frame(rx: 20), at: 0.016)
        let outputs = c.tick(at: 1)
        XCTAssertEqual(orients(outputs).map(\.0), [freecad])
    }
}

/// The App's `ViewCommand` bits, restated so the tests pin the contract.
private enum ViewCommandBit {
    static let front: UInt32 = 1 << 1
    static let top: UInt32 = 1 << 5
    static let level: UInt32 = 1 << 8
}
