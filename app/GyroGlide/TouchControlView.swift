import SwiftUI
import UIKit

/// The control page: the whole screen is a control surface of grip zones
/// that can be hit blind (plans/IPHONE_CONTROL_UX.md, Phase 2). The zone
/// is the one the thumb lands in and holds for the whole grab.
///
/// - Rotate zone (lower part): phone motion turns the model, in the selected
///   mode (grab and turn, or tilt for speed); a vertical drag zooms.
/// - Pan zone (upper part): a finger drag slides the model, like a trackpad.
/// - A double tap fits all. The gear opens the settings sheet.
struct TouchControlView: View {
    @ObservedObject var motionManager: MotionManager
    @ObservedObject var udp: UDPClient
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
    @State private var axes = WireAxes.zero
    @State private var streamingTimer: DispatchSourceTimer?

    private var mode: Binding<SteeringMode> {
        Binding(
            get: { SteeringMode(rawValue: modeRaw) ?? .grab },
            set: { modeRaw = $0.rawValue }
        )
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                TouchSurfaceView(
                    panZoneFraction: Self.panZoneFraction,
                    onTouchDown: { zone in
                        self.zone = zone
                        input.update { $0 = TouchSnapshot(zone: zone) }
                        startStreaming()
                    },
                    onDrag: { translation in
                        input.update { $0.translation = translation }
                    },
                    onTouchUp: { stopStreaming() },
                    onDoubleTap: { fitAll() }
                )

                zones(height: geo.size.height)
                    .allowsHitTesting(false)

                topBar
            }
        }
        .onDisappear { stopStreaming() }
    }

    /// Share of the surface, from the top, that is the pan zone.
    static let panZoneFraction = 0.4

    // MARK: - Zones

    private func zones(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            zoneLabel(
                .pan, title: "Pan", systemImage: "arrow.up.and.down.and.arrow.left.and.right",
                hint: "Drag to move the model"
            )
            .frame(height: height * Self.panZoneFraction)
            Rectangle().fill(Color.white.opacity(0.15)).frame(height: 1)
            zoneLabel(
                .rotate, title: "Rotate", systemImage: "rotate.3d",
                hint: mode.wrappedValue == .grab
                    ? "Hold and turn the phone · swipe up or down to zoom"
                    : "Hold and tilt the phone · swipe up or down to zoom"
            )
            .overlay(alignment: .bottom) {
                VStack(spacing: 8) {
                    if isStreaming { axisBars }
                    Text("Double tap to fit all")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.45))
                }
                .padding(.horizontal)
                .padding(.bottom, 40)
            }
        }
    }

    private func zoneLabel(_ which: ControlZone, title: String, systemImage: String, hint: String)
        -> some View
    {
        let active = isStreaming && zone == which
        return ZStack {
            Rectangle().fill(active ? Color.green.opacity(0.18) : Color.clear)
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 40))
                Text(title).font(.title2.weight(.semibold))
                Text(hint).font(.caption)
                    .opacity(0.7)
            }
            .foregroundColor(.white.opacity(active ? 0.9 : 0.4))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Top bar

    private var topBar: some View {
        VStack {
            HStack(spacing: 12) {
                Picker("Rotation", selection: mode) {
                    Text("Grab").tag(SteeringMode.grab)
                    Text("Tilt").tag(SteeringMode.tilt)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
                .disabled(isStreaming)

                Spacer()

                Button {
                    stopStreaming()
                    showsSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundColor(.white.opacity(0.7))
                        .padding(8)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .disabled(isStreaming)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Spacer()
        }
    }

    // MARK: - Streaming

    /// Copies the settings into the steering. Only called while no grab
    /// runs, because the send timer reads them from its own queue.
    private func applySettings() {
        steering.mode = mode.wrappedValue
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
        guard udp.isConnected else { return }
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
        t.setEventHandler {
            let result = steering.axes(
                sample: motionManager.latestSample(), touch: input.snapshot(),
                now: ProcessInfo.processInfo.systemUptime)
            let c = result.counts

            counter += 1
            udp.send(
                frame: MotionFrame(
                    sequence: counter, source: "iphone",
                    rx: c.rx, ry: c.ry, rz: c.rz, x: c.x, y: c.y, z: c.z))

            Task { @MainActor in axes = result }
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
            udp.send(frame: MotionFrame(sequence: 0, source: "iphone"))
        }
        motionManager.stop()
        isStreaming = false
        axes = .zero
    }

    /// Asks the plugin to fit all: three frames with the fit-all bit, in case
    /// one is lost, then one without it so the next request is a new edge.
    private func fitAll() {
        guard udp.isConnected else { return }
        for _ in 0..<3 {
            udp.send(
                frame: MotionFrame(sequence: 0, source: "iphone", buttons: MotionFrame.fitAllButton)
            )
        }
        udp.send(frame: MotionFrame(sequence: 0, source: "iphone"))
    }

    // MARK: - Axis display

    private var axisBars: some View {
        let c = axes.counts
        return VStack(spacing: 4) {
            axisRow("RX", c.rx, .orange)
            axisRow("RY", c.ry, .orange)
            axisRow("RZ", c.rz, .orange)
            axisRow("X", c.x, .cyan)
            axisRow("Y", c.y, .cyan)
            axisRow("Z", c.z, .cyan)
        }
        .padding(8)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func axisRow(_ label: String, _ value: Int16, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption2.monospaced().bold())
                .foregroundColor(color)
                .frame(width: 24, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color)
                        .frame(width: barWidth(Double(value), in: geo.size.width))
                        .offset(x: barOffset(Double(value), in: geo.size.width))
                }
            }
            .frame(height: 5)
            Text("\(value)")
                .font(.caption2.monospaced())
                .foregroundColor(.white)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private func barWidth(_ v: Double, in total: Double) -> Double {
        abs(v) / 350.0 * total * 0.5
    }

    private func barOffset(_ v: Double, in total: Double) -> Double {
        total * 0.5 + (v / 350.0 * total * 0.5) - barWidth(v, in: total)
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
