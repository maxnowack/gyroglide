import CoreHaptics
import SwiftUI
import UIKit

/// The control page: the whole screen is a control surface of two grip
/// zones that can be hit blind (plans/IPHONE_CONTROL_UX.md, Phase 3a). The
/// zone is the one the thumb lands in and holds for the whole grab.
///
/// - Rotate zone (lower part): phone motion turns the model, in the mode
///   chosen in the settings; a vertical swipe zooms.
/// - Move zone (upper part): a finger drag slides the model, like a trackpad.
/// - A double tap fits all. The status opens the settings, as does the gear.
/// - The views button picks a standard view or levels the horizon; the CAD
///   app's snaps and detents come back as haptics (plans/IPHONE_CONTROL_UX.md,
///   Phase 3b).
struct TouchControlView: View {
    @ObservedObject var motionManager: MotionManager
    @ObservedObject var connection: BridgeConnection
    let steering: Steering

    @Binding var isStreaming: Bool
    @Binding var showsSettings: Bool

    @AppStorage(TuningKey.mode) private var modeRaw = SteeringMode.grab.rawValue
    @AppStorage(TuningKey.grabGain) private var grabGain = TuningDefault.grabGain
    @AppStorage(TuningKey.tiltMaxSpeed) private var tiltMaxSpeed = TuningDefault.tiltMaxSpeed
    @AppStorage(TuningKey.tiltDeadzone) private var tiltDeadzone = TuningDefault.tiltDeadzone
    @AppStorage(TuningKey.tiltCurve) private var tiltCurve = TuningDefault.tiltCurve
    @AppStorage(TuningKey.tiltFullTilt) private var tiltFullTilt = TuningDefault.tiltFullTilt
    @AppStorage(TuningKey.panSpeed) private var panSpeed = TuningDefault.panSpeed
    @AppStorage(TuningKey.zoomSpeed) private var zoomSpeed = TuningDefault.zoomSpeed

    @State private var input = ControlInput()
    @State private var zone: ControlZone = .rotate
    @State private var streamingTimer: DispatchSourceTimer?
    @State private var feedbackHaptics = FeedbackHaptics()

    /// Share of the surface, from the top, that is the move zone.
    static let panZoneFraction = 0.4

    private var mode: SteeringMode { SteeringMode(rawValue: modeRaw) ?? .grab }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Backdrop()
                zones(geo)
                touchSurface(geo)
                chrome
            }
        }
        .onAppear {
            let haptics = feedbackHaptics
            connection.udp.onFeedback = { haptics.play($0) }
        }
        .onDisappear {
            connection.udp.onFeedback = nil
            stopStreaming()
        }
    }

    private func zones(_ geo: GeometryProxy) -> some View {
        GlassGroup {
            VStack(spacing: Theme.Spacing.m) {
                GripZone(
                    systemImage: "hand.point.up.left",
                    title: "Move",
                    hint: "Drag to move the model",
                    isActive: isStreaming && zone == .pan
                )
                .frame(height: zoneHeight(geo, fraction: Self.panZoneFraction))
                GripZone(
                    systemImage: "rotate.3d",
                    title: "Turn",
                    hint: mode == .grab
                        ? "Hold and turn your phone\nSwipe up or down to zoom"
                        : "Hold and tilt your phone\nSwipe up or down to zoom",
                    isActive: isStreaming && zone == .rotate
                )
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.top, Self.zonesTop)
        .padding(.bottom, Self.zonesBottom)
        .allowsHitTesting(false)
    }

    private func touchSurface(_ geo: GeometryProxy) -> some View {
        TouchSurfaceView(
            // The boundary between the zones as drawn, as a share of the surface.
            panZoneFraction: (Self.zonesTop + zoneHeight(geo, fraction: Self.panZoneFraction)
                + Theme.Spacing.m / 2) / max(geo.size.height, 1),
            onTouchDown: { zone in
                self.zone = zone
                input.update { $0 = TouchSnapshot(zone: zone) }
                startStreaming()
            },
            onDrag: { translation in
                input.update { $0.translation = translation }
            },
            onTouchUp: { stopStreaming() },
            onDoubleTap: { sendCommand(MotionFrame.fitAllButton) }
        )
        .accessibilityElement()
        .accessibilityLabel("Control surface")
        .accessibilityHint("Move the model in the upper area, turn it in the lower area.")
        .accessibilityAction(named: "Fit all") { sendCommand(MotionFrame.fitAllButton) }
    }

    private var chrome: some View {
        VStack {
            HStack {
                StatusDot(state: connection.status) { openSettings() }
                Spacer()
                CornerIconButton(systemImage: "gearshape", label: "Settings") { openSettings() }
            }
            .padding(.horizontal, Theme.Spacing.xl)
            Spacer()
            ZStack {
                Text("Double-tap to fit all")
                    .font(Theme.Typography.footnote)
                    .foregroundStyle(Theme.Colors.onBackdropSecondary)
                    .accessibilityHidden(true)
                HStack {
                    Spacer()
                    viewsMenu
                }
            }
            .padding(.horizontal, Theme.Spacing.xl)
        }
        .disabled(isStreaming)
    }

    private var viewsMenu: some View {
        CornerMenu(systemImage: "cube", label: "Views") {
            Section {
                ForEach(ViewCommand.allCases.filter { $0 != .level }, id: \.self) { command in
                    Button(command.title) { sendCommand(command.button) }
                }
            }
            Section {
                Button("Level the horizon", systemImage: "level") {
                    sendCommand(ViewCommand.level.button)
                }
                Button("Fit all", systemImage: "arrow.up.left.and.arrow.down.right") {
                    sendCommand(MotionFrame.fitAllButton)
                }
            }
        }
        .disabled(!connection.canSend)
    }

    /// Where the zones start and end, below the status row and above the views row.
    private static let zonesTop = Theme.Size.tapTarget + Theme.Spacing.l
    private static let zonesBottom = Theme.Size.tapTarget + Theme.Spacing.s

    /// The move zone's height: its share of the area the zones fill.
    private func zoneHeight(_ geo: GeometryProxy, fraction: Double) -> CGFloat {
        let area = geo.size.height - Self.zonesTop - Self.zonesBottom - Theme.Spacing.m
        return max(0, area * fraction)
    }

    private func openSettings() {
        stopStreaming()
        showsSettings = true
    }

    // MARK: - Streaming

    /// Copies the settings into the steering. Only called while no grab
    /// runs, because the send timer reads them from its own queue.
    private func applySettings() {
        steering.mode = mode
        steering.grab.gain = grabGain
        steering.tilt.maxDegreesPerSecond = tiltMaxSpeed
        steering.tilt.deadzoneDegrees = tiltDeadzone
        steering.tilt.curve = tiltCurve
        steering.tilt.fullTiltDegrees = tiltFullTilt
        steering.panPercentPerPoint = panSpeed
        steering.zoomEFoldsPerPoint = zoomSpeed
    }

    private func startStreaming() {
        guard !isStreaming else { return }
        guard connection.canSend else { return }
        applySettings()
        steering.reset()
        motionManager.start()
        isStreaming = true
        startTimer()
    }

    private func startTimer() {
        var counter: UInt64 = 0
        let input = input
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: .milliseconds(16))
        let udp = connection.udp
        t.setEventHandler {
            let c = steering.axes(
                sample: motionManager.latestSample(), touch: input.snapshot(),
                now: ProcessInfo.processInfo.systemUptime
            ).counts

            counter += 1
            udp.send(
                frame: MotionFrame(
                    sequence: counter, source: "iphone",
                    rx: c.rx, ry: c.ry, rz: c.rz, x: c.x, y: c.y, z: c.z))

        }
        t.resume()
        streamingTimer = t
    }

    /// Ends the stream; every path that ends it calls this (app/AGENTS.md).
    private func stopStreaming() {
        guard isStreaming else { return }
        streamingTimer?.cancel()
        streamingTimer = nil
        // Send 3 neutral frames so the bridge doesn't hang
        for _ in 0..<3 {
            connection.udp.send(frame: MotionFrame(sequence: 0, source: "iphone"))
        }
        motionManager.stop()
        isStreaming = false
    }

    /// Asks the CAD app to run a view command (ADR 0007): three frames with
    /// its bit, in case one is lost, then one without it so the next
    /// request is a new edge.
    private func sendCommand(_ button: UInt32) {
        guard connection.canSend else { return }
        for _ in 0..<3 {
            connection.udp.send(frame: MotionFrame(sequence: 0, source: "iphone", buttons: button))
        }
        connection.udp.send(frame: MotionFrame(sequence: 0, source: "iphone"))
    }

}

// MARK: - Feedback haptics

/// Plays the CAD app's view feedback as patterns of its own, so it cannot
/// be mistaken for the taps of grab, release and fit all: a detent is a
/// short low rumble with a knock at its edge, leaving one a shorter, softer
/// rumble, a snap a knock, a fading rumble and a second knock. Falls back to a heavy impact on a device
/// without Core Haptics.
@MainActor
private final class FeedbackHaptics {
    private let engine: CHHapticEngine?
    private let detent = FeedbackHaptics.pattern([
        .transient(at: 0, intensity: 1.0, sharpness: 0.5),
        .continuous(at: 0, duration: 0.09, intensity: 1.0, sharpness: 0.1),
    ])
    private let exit = FeedbackHaptics.pattern([
        .continuous(at: 0, duration: 0.05, intensity: 0.7, sharpness: 0.1)
    ])
    private let snap = FeedbackHaptics.pattern(
        [
            .transient(at: 0, intensity: 1.0, sharpness: 1.0),
            .continuous(at: 0.02, duration: 0.18, intensity: 1.0, sharpness: 0.2),
            .transient(at: 0.21, intensity: 1.0, sharpness: 0.8),
        ],
        curve: CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                .init(relativeTime: 0.02, value: 1.0), .init(relativeTime: 0.2, value: 0.3),
            ],
            relativeTime: 0))
    private let fallback = UIImpactFeedbackGenerator(style: .heavy)
    private var filter = FeedbackFilter()

    init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics,
            let engine = try? CHHapticEngine()
        else {
            engine = nil
            return
        }
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        engine.resetHandler = { [weak engine] in try? engine?.start() }
        self.engine = engine
    }

    func play(_ feedback: ViewFeedback) {
        guard filter.accept(feedback, at: ProcessInfo.processInfo.systemUptime) else { return }
        let pattern =
            switch feedback.event {
            case .detent: detent
            case .exit: exit
            case .snapped: snap
            }
        guard let engine, let pattern else {
            fallback.impactOccurred(intensity: 1.0)
            return
        }
        do {
            try engine.start()
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            fallback.impactOccurred(intensity: 1.0)
        }
    }

    private static func pattern(_ events: [CHHapticEvent], curve: CHHapticParameterCurve? = nil)
        -> CHHapticPattern?
    {
        try? CHHapticPattern(events: events, parameterCurves: curve.map { [$0] } ?? [])
    }
}

extension CHHapticEvent {
    fileprivate static func transient(at time: TimeInterval, intensity: Float, sharpness: Float)
        -> CHHapticEvent
    {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: time)
    }

    fileprivate static func continuous(
        at time: TimeInterval, duration: TimeInterval, intensity: Float, sharpness: Float
    ) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: time, duration: duration)
    }
}

// MARK: - UIKit touch surface

private struct TouchSurfaceView: UIViewRepresentable {
    let panZoneFraction: Double
    let onTouchDown: (ControlZone) -> Void
    let onDrag: (SIMD2<Double>) -> Void
    let onTouchUp: () -> Void
    let onDoubleTap: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.panZoneFraction = panZoneFraction
        view.onTouchDown = onTouchDown
        view.onDrag = onDrag
        view.onTouchUp = onTouchUp
        view.onDoubleTap = onDoubleTap
    }
}

/// Tracks the grip with a zero-delay long press, which also reports the
/// finger's travel, plus a double tap that runs alongside it. Plays the
/// haptics: a firm tap on grab, a light one on release, a rigid one on fit all.
private final class TouchView: UIView, UIGestureRecognizerDelegate {
    var panZoneFraction = 0.4
    var onTouchDown: ((ControlZone) -> Void)?
    var onDrag: ((SIMD2<Double>) -> Void)?
    var onTouchUp: (() -> Void)?
    var onDoubleTap: (() -> Void)?

    private var start = CGPoint.zero

    private let grabHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let releaseHaptic = UIImpactFeedbackGenerator(style: .light)
    private let fitHaptic = UIImpactFeedbackGenerator(style: .rigid)

    override init(frame: CGRect) {
        super.init(frame: frame)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        press.minimumPressDuration = 0
        press.allowableMovement = .greatestFiniteMagnitude
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        for g in [press, doubleTap] as [UIGestureRecognizer] {
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delegate = self
            addGestureRecognizer(g)
        }
    }

    required init?(coder: NSCoder) { nil }

    @objc private func handlePress(_ g: UILongPressGestureRecognizer) {
        let point = g.location(in: self)
        switch g.state {
        case .began:
            start = point
            grabHaptic.impactOccurred()
            onTouchDown?(point.y < bounds.height * panZoneFraction ? .pan : .rotate)
        case .changed:
            onDrag?(SIMD2(Double(point.x - start.x), Double(point.y - start.y)))
        case .ended, .cancelled, .failed:
            releaseHaptic.impactOccurred()
            onTouchUp?()
        default:
            break
        }
    }

    @objc private func handleDoubleTap() {
        fitHaptic.impactOccurred()
        onDoubleTap?()
    }

    func gestureRecognizer(
        _: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
