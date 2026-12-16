import Foundation

/// Runs `ViewCoordinator` on the main queue: iPhone frames pass through it
/// to the receivers, receiver poses feed it, and a timer ends the stream
/// (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md).
@MainActor
final class ViewDirector {
    private let broadcaster: ReceiverBroadcaster
    private let onFeedback: (ViewFeedback) -> Void
    private var coordinator = ViewCoordinator()
    private var timer: DispatchSourceTimer?

    init(broadcaster: ReceiverBroadcaster, onFeedback: @escaping (ViewFeedback) -> Void) {
        self.broadcaster = broadcaster
        self.onFeedback = onFeedback
    }

    /// Forwards an iPhone frame, with the view commands turned into `orient`.
    func forward(_ frame: MotionFrame) {
        let (forward, outputs) = coordinator.frame(frame, at: ProcessInfo.processInfo.systemUptime)
        broadcaster.send(frame: forward)
        perform(outputs)
        if coordinator.isStreaming { startTimer() }
    }

    func receive(_ pose: ViewPose, from port: UInt16) {
        coordinator.pose(pose, from: port)
    }

    private func perform(_ outputs: [ViewCoordinator.Output]) {
        for output in outputs {
            switch output {
            case .orient(let port, let pose):
                broadcaster.sendOrient(pose, to: port)
            case .feedback(let feedback):
                debugLog("View feedback: \(feedback.event.rawValue) \(feedback.view.rawValue)")
                onFeedback(feedback)
            }
        }
    }

    /// Checks every 20 ms while a stream runs; stops once it has ended.
    private func startTimer() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
        source.resume()
        timer = source
    }

    private func tick() {
        perform(coordinator.tick(at: ProcessInfo.processInfo.systemUptime))
        if !coordinator.isStreaming {
            timer?.cancel()
            timer = nil
        }
    }
}
