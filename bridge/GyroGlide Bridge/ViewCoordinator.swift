import Foundation

/// Decides what the Bridge sends besides the frames themselves: `orient`
/// to the receivers for the view commands and for a snap, and feedback to
/// the App (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md).
///
/// It sees the iPhone's frames and each receiver's reported pose, and keeps
/// one `ViewSnapper` per receiver, because two CAD apps rarely show the same
/// view. A stream starts with the first frame that moves and ends when no
/// frame has come for `streamGap`; a held, still phone sends zero frames and
/// keeps it going. A command frame, which does not move, starts none.
struct ViewCoordinator {
    /// Silence after which a stream counts as ended, seconds; the receivers'
    /// own stale timeout.
    static let streamGap = 0.15

    /// The `buttons` bits of the view commands, bit 1 to bit 8, in the App's
    /// `ViewCommand` order (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md).
    static let viewBits: UInt32 = 0b1_1111_1110

    enum Output: Equatable {
        /// Turn this receiver onto this pose.
        case orient(port: UInt16, pose: ViewPose)
        /// Tell the phone.
        case feedback(ViewFeedback)
    }

    private var poses: [UInt16: ViewPose] = [:]
    private var snappers: [UInt16: ViewSnapper] = [:]
    private var lastButtons: UInt32 = 0
    private var lastFrameAt: TimeInterval?
    private(set) var isStreaming = false

    /// A receiver's latest pose.
    mutating func pose(_ pose: ViewPose, from port: UInt16) {
        poses[port] = pose
    }

    /// One iPhone frame: the frame to forward, with the view bits cleared,
    /// and what else to send.
    mutating func frame(_ frame: MotionFrame, at now: TimeInterval) -> (
        forward: MotionFrame, outputs: [Output]
    ) {
        var outputs: [Output] = []
        let rose = frame.buttons & ~lastButtons & Self.viewBits
        lastButtons = frame.buttons
        if rose != 0 {
            // Only the lowest risen bit counts; the App sends one at a time.
            let bit = UInt32(rose.trailingZeroBitCount)
            for (port, pose) in poses.sorted(by: { $0.key < $1.key }) {
                if let target = Self.command(bit, from: pose) {
                    outputs.append(.orient(port: port, pose: target))
                }
            }
        }

        lastFrameAt = now
        let moves =
            frame.x != 0 || frame.y != 0 || frame.z != 0
            || frame.rx != 0 || frame.ry != 0 || frame.rz != 0
        if moves { isStreaming = true }
        if isStreaming {
            for (port, pose) in poses.sorted(by: { $0.key < $1.key }) {
                let reports = snappers[port, default: ViewSnapper()].observe(pose, at: now)
                outputs += reports.map(Output.feedback)
            }
        }

        var forward = frame
        forward.buttons &= ~Self.viewBits
        return (forward, outputs)
    }

    /// Called on a timer: once the stream has gone quiet for `streamGap`,
    /// the snaps it ends in.
    mutating func tick(at now: TimeInterval) -> [Output] {
        guard isStreaming, let last = lastFrameAt, now - last >= Self.streamGap else { return [] }
        isStreaming = false
        var outputs: [Output] = []
        for (port, pose) in poses.sorted(by: { $0.key < $1.key }) {
            guard let snap = snappers[port]?.streamEnded(at: pose) else { continue }
            outputs.append(.orient(port: port, pose: snap.pose))
            outputs.append(.feedback(ViewFeedback(event: .snapped, view: snap.view)))
        }
        snappers = [:]
        return outputs
    }

    /// The pose a view command turns to; nil for an unknown bit.
    static func command(_ bit: UInt32, from pose: ViewPose) -> ViewPose? {
        let views: [ViewFeedback.View] = [.front, .back, .left, .right, .top, .bottom, .isometric]
        switch bit {
        case 1...7: return ViewMath.standard(views[Int(bit) - 1])
        case 8: return ViewMath.level(pose)
        default: return nil
        }
    }
}
