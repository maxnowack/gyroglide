import Foundation

/// The snapping decisions for one receiver during one stream
/// (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md).
///
/// A view that stays inside a snap cone for `dwell` arms it and reports a
/// detent, so a view swept past stays silent. It stays armed until the view
/// leaves the wider `releaseCone`, which reports an exit, so a release that
/// drifts a little still snaps. When the stream ends, an armed view, or a
/// cone the view is inside, is snapped onto. A stream that starts inside a
/// cone reports nothing until the view leaves that cone.
struct ViewSnapper {
    /// The cone, degrees, that arms a view once the view has stayed inside it.
    static let cone = 6.0
    /// How long the view stays inside a cone before it arms, seconds.
    static let dwell = 0.15
    /// The cone, degrees, an armed view has to leave before it disarms.
    static let releaseCone = 10.0

    /// A report for the App, in the order it happened.
    typealias Report = ViewFeedback

    private(set) var isStreaming = false
    private var ignored: ViewMath.SnapDirection?
    private var pending: (direction: ViewMath.SnapDirection, since: TimeInterval)?
    private var armed: ViewMath.SnapDirection?

    /// Called for every frame of a running stream, with the receiver's
    /// latest pose; a held, still phone keeps calling it, which is what
    /// lets the dwell run out while the view stands still.
    mutating func observe(_ pose: ViewPose, at now: TimeInterval) -> [Report] {
        let found = ViewMath.nearestSnap(pose, within: Self.cone)
        guard isStreaming else {
            isStreaming = true
            ignored = found
            return []
        }
        if let start = ignored {
            if found == start { return [] }
            ignored = nil
        }
        var reports: [Report] = []
        if let current = armed {
            if ViewMath.looks(pose, within: Self.releaseCone, of: current.forward) {
                return reports
            }
            reports.append(Report(event: .exit, view: current.view))
            armed = nil
        }
        guard let found else {
            pending = nil
            return reports
        }
        if pending?.direction != found {
            pending = (found, now)
        }
        if let pending, now - pending.since >= Self.dwell {
            armed = found
            self.pending = nil
            reports.append(Report(event: .detent, view: found.view))
        }
        return reports
    }

    /// Called once when the stream ends: the pose to turn the receiver to
    /// and the view it lands on, or nil to leave the view where it is.
    mutating func streamEnded(at pose: ViewPose) -> (pose: ViewPose, view: ViewFeedback.View)? {
        defer { self = ViewSnapper() }
        guard isStreaming,
            let target = armed ?? ViewMath.nearestSnap(pose, within: Self.cone)
        else { return nil }
        return (ViewMath.on(target.forward, from: pose), target.view)
    }
}
