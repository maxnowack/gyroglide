import Foundation

/// A receiver's report about the view, sent back through the Bridge to the
/// App so the phone can play a haptic detent
/// (docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).
/// Copied in `bridge/GyroGlide Bridge/ViewFeedback.swift`; `ViewFeedback` is identical in both, and the App adds `FeedbackFilter`.
struct ViewFeedback: Equatable, Sendable {
    enum Event: String, Sendable { case detent, exit, snapped }
    enum View: String, Sendable { case front, back, left, right, top, bottom, isometric }

    let event: Event
    let view: View

    private struct Wire: Codable {
        let magic: String
        let version: Int
        let type: String
        let event: String
        let view: String
    }

    /// The feedback in a datagram, or nil unless it is a well-formed v1
    /// feedback object naming a known event and view.
    static func decode(_ data: Data) -> ViewFeedback? {
        guard data.count <= 512,
            let wire = try? JSONDecoder().decode(Wire.self, from: data),
            wire.magic == "GYROGLIDE", wire.version == 1, wire.type == "feedback",
            let event = Event(rawValue: wire.event), let view = View(rawValue: wire.view)
        else { return nil }
        return ViewFeedback(event: event, view: view)
    }

    /// The canonical datagram for this feedback.
    func encoded() -> Data {
        let wire = Wire(
            magic: "GYROGLIDE", version: 1, type: "feedback", event: event.rawValue,
            view: view.rawValue)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(wire)) ?? Data()
    }
}

/// Drops a feedback identical to the one before it within a short window:
/// with two receivers running, both report the same detent.
struct FeedbackFilter {
    static let window: TimeInterval = 0.1

    private var last: (feedback: ViewFeedback, at: TimeInterval)?

    /// True if the feedback should be felt.
    mutating func accept(_ feedback: ViewFeedback, at now: TimeInterval) -> Bool {
        if let last, last.feedback == feedback, now - last.at < Self.window {
            return false
        }
        last = (feedback, now)
        return true
    }
}
