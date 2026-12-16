import Foundation
import XCTest

@testable import GyroGlideCore

final class ViewFeedbackTests: XCTestCase {
    private func decode(_ text: String) -> ViewFeedback? {
        ViewFeedback.decode(Data(text.utf8))
    }

    func testDecodesAWellFormedFeedback() {
        XCTAssertEqual(
            decode(
                #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent","view":"top"}"#
            ),
            ViewFeedback(event: .detent, view: .top))
        XCTAssertEqual(
            decode(
                #"{"view":"isometric","event":"snapped","type":"feedback","version":1,"magic":"GYROGLIDE"}"#
            ),
            ViewFeedback(event: .snapped, view: .isometric))
        XCTAssertEqual(
            decode(
                #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"exit","view":"left"}"#
            ),
            ViewFeedback(event: .exit, view: .left))
    }

    func testRefusesAnythingElse() {
        let refused = [
            #"{"magic":"OTHER","version":1,"type":"feedback","event":"detent","view":"top"}"#,
            #"{"magic":"GYROGLIDE","version":2,"type":"feedback","event":"detent","view":"top"}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"frame","event":"detent","view":"top"}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"explode","view":"top"}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent","view":"level"}"#,
            #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent"}"#,
            #"{"magic":"GYROGLIDE","version":1,"sequence":1,"timestampNs":0,"source":"iphone","x":0,"y":0,"z":0,"rx":0,"ry":0,"rz":0,"buttons":0}"#,
            "garbage",
            "",
        ]
        for text in refused {
            XCTAssertNil(decode(text), text)
        }
        let padded =
            #"{"magic":"GYROGLIDE","version":1,"type":"feedback","event":"detent","view":"top","pad":""#
            + String(repeating: "x", count: 600) + #""}"#
        XCTAssertNil(decode(padded), "oversized datagram")
    }

    func testEncodingRoundTrips() {
        let feedback = ViewFeedback(event: .snapped, view: .front)
        XCTAssertEqual(ViewFeedback.decode(feedback.encoded()), feedback)
    }

    func testTheFilterDropsATwinWithinTheWindowOnly() {
        var filter = FeedbackFilter()
        let detent = ViewFeedback(event: .detent, view: .top)
        XCTAssertTrue(filter.accept(detent, at: 10.0))
        XCTAssertFalse(filter.accept(detent, at: 10.05))
        XCTAssertTrue(filter.accept(ViewFeedback(event: .snapped, view: .top), at: 10.06))
        XCTAssertTrue(filter.accept(detent, at: 10.07))
        XCTAssertTrue(filter.accept(detent, at: 10.3))
    }

    func testViewCommandsAreBitsOneToEight() {
        XCTAssertEqual(ViewCommand.allCases.map(\.button), (1...8).map { UInt32(1) << UInt32($0) })
        XCTAssertFalse(ViewCommand.allCases.contains { $0.button == MotionFrame.fitAllButton })
    }
}
