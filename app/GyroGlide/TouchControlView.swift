import SwiftUI
import UIKit

/// Page 2: the control surface, built as grip zones that can be hit blind
/// (plans/IPHONE_CONTROL_UX.md, Phase 2).
///
/// - Rotate zone (lower part): while the thumb rests here, phone motion turns
///   the model, in the selected mode (grab and turn, or tilt for speed).
/// - Pan zone (upper part): the same motion slides the model.
/// - Pinch anywhere zooms; double tap fits all.
///
/// The touch surface is a UIKit view whose recognizers all run alongside
/// the TabView's page swipe; see `TouchView`.
struct TouchControlView: View {
    @ObservedObject var motionManager: MotionManager
    @ObservedObject var udp: UDPClient
    let steering: Steering

    @Binding var isStreaming: Bool
    @Binding var selectedTab: Int

    @AppStorage("steering.mode") private var modeRaw = SteeringMode.grab.rawValue
    @AppStorage("steering.grab.gain") private var grabGain = 2.0
    @AppStorage("steering.grab.panGain") private var grabPanGain = 2.5
    @AppStorage("steering.tilt.maxSpeed") private var tiltMaxSpeed = 120.0
    @AppStorage("steering.tilt.deadzone") private var tiltDeadzone = 5.0
    @AppStorage("steering.tilt.curve") private var tiltCurve = 2.0
    @AppStorage("steering.pinchGain") private var pinchGain = 1.0

    @State private var input = ControlInput()
    @State private var zone: ControlZone = .rotate
    @State private var showsTuning = false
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
                TouchSurfaceView(
                    panZoneFraction: Self.panZoneFraction,
                    onTouchDown: { zone in
                        self.zone = zone
                        input.update { $0 = TouchSnapshot(zone: zone) }
                        startStreaming()
                    },
                    onZoneChange: { zone in
                        self.zone = zone
                        input.update { $0.zone = zone }
                    },
                    onPinch: { pinching, logScale in
                        input.update {
                            $0.pinching = pinching
                            $0.pinchLogScale = logScale
                        }
                    },
                    onTouchUp: { stopStreaming() },
                    onDoubleTap: { fitAll() }
                )

                zones(height: geo.size.height)
                    .allowsHitTesting(false)

                topBar
            }
        }
        .sheet(isPresented: $showsTuning) { tuningSheet }
        .onDisappear { stopStreaming() }
    }

    /// Share of the surface, from the top, that is the pan zone.
    static let panZoneFraction = 0.4

    // MARK: - Zones

    private func zones(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            zoneLabel(
                .pan, title: "Pan", systemImage: "arrow.up.and.down.and.arrow.left.and.right",
                hint: "Hold here and point the phone")
                .frame(height: height * Self.panZoneFraction)
            Rectangle().fill(Color.white.opacity(0.15)).frame(height: 1)
            zoneLabel(
                .rotate, title: "Rotate", systemImage: "rotate.3d",
                hint: mode.wrappedValue == .grab
                    ? "Hold here and turn the phone" : "Hold here and tilt the phone")
                .overlay(alignment: .bottom) {
                    VStack(spacing: 8) {
                        if isStreaming { axisBars }
                        Text("Pinch to zoom · Double tap to fit all")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 40)
                }
        }
    }

    private func zoneLabel(_ which: ControlZone, title: String, systemImage: String, hint: String) -> some View {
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
                Button {
                    stopStreaming()
                    selectedTab = 0
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Settings").font(.system(size: 13))
                    }
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Picker("Rotation", selection: mode) {
                    Text("Grab").tag(SteeringMode.grab)
                    Text("Tilt").tag(SteeringMode.tilt)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
                .disabled(isStreaming)

                Spacer()

                Button {
                    showsTuning = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundColor(.white.opacity(0.7))
                        .padding(8)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tuning")
                .disabled(isStreaming)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Spacer()
        }
    }

    // MARK: - Tuning

    private var tuningSheet: some View {
        NavigationStack {
            Form {
                Section("Grab and turn") {
                    slider("Turn gain", value: $grabGain, in: 0.5...4, format: "%.1f×")
                    slider("Pan per degree", value: $grabPanGain, in: 0.5...6, format: "%.1f %%")
                }
                Section("Tilt for speed") {
                    slider("Top speed", value: $tiltMaxSpeed, in: 30...360, format: "%.0f °/s")
                    slider("Deadzone", value: $tiltDeadzone, in: 0...15, format: "%.0f°")
                    slider("Curve", value: $tiltCurve, in: 1...3, format: "%.1f")
                }
                Section("Zoom") {
                    slider("Pinch gain", value: $pinchGain, in: 0.5...3, format: "%.1f×")
                }
                Section {
                    Button("Reset to defaults", role: .destructive) { resetTuning() }
                }
            }
            .navigationTitle("Tuning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showsTuning = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>,
                        format: String) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .accessibilityLabel(title)
        }
    }

    private func resetTuning() {
        grabGain = 2.0
        grabPanGain = 2.5
        tiltMaxSpeed = 120
        tiltDeadzone = 5
        tiltCurve = 2.0
        pinchGain = 1.0
    }

    // MARK: - Streaming

    /// Copies the settings into the steering. Only called while no grab
    /// runs, because the send timer reads them from its own queue.
    private func applySettings() {
        steering.mode = mode.wrappedValue
        steering.grab.gain = grabGain
        steering.grab.panGain = grabPanGain
        steering.tilt.maxDegreesPerSecond = tiltMaxSpeed
        steering.tilt.deadzoneDegrees = tiltDeadzone
        steering.tilt.curve = tiltCurve
        steering.pinchGain = pinchGain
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
            udp.send(frame: MotionFrame(sequence: counter, source: "iphone",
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
            udp.send(frame: MotionFrame(sequence: 0, source: "iphone", buttons: MotionFrame.fitAllButton))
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
    let onZoneChange: (ControlZone) -> Void
    let onPinch: (_ pinching: Bool, _ logScale: Double) -> Void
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
        view.onZoneChange = onZoneChange
        view.onPinch = onPinch
        view.onTouchUp = onTouchUp
        view.onDoubleTap = onDoubleTap
    }
}

/// Tracks the grip with a zero-delay long press, plus a pinch and a double
/// tap. Every recognizer runs alongside the others and the TabView's page
/// swipe, so a grab survives a swipe and only ends when the finger lifts.
/// Plays the haptics: a firm tap on grab, a light one on release, a tick on
/// a zone change, a rigid one on fit all.
private final class TouchView: UIView, UIGestureRecognizerDelegate {
    var panZoneFraction = 0.4
    var onTouchDown: ((ControlZone) -> Void)?
    var onZoneChange: ((ControlZone) -> Void)?
    var onPinch: ((Bool, Double) -> Void)?
    var onTouchUp: (() -> Void)?
    var onDoubleTap: (() -> Void)?

    private var zone: ControlZone = .rotate
    private var pinching = false
    /// ln(scale) summed over the pinches finished during this grab.
    private var pinchBase = 0.0

    private let grabHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let releaseHaptic = UIImpactFeedbackGenerator(style: .light)
    private let fitHaptic = UIImpactFeedbackGenerator(style: .rigid)
    private let zoneHaptic = UISelectionFeedbackGenerator()

    override init(frame: CGRect) {
        super.init(frame: frame)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        press.minimumPressDuration = 0
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        for g in [press, pinch, doubleTap] as [UIGestureRecognizer] {
            g.cancelsTouchesInView = false
            g.delaysTouchesBegan = false
            g.delegate = self
            addGestureRecognizer(g)
        }
        isMultipleTouchEnabled = true
    }

    required init?(coder: NSCoder) { nil }

    private func zone(at point: CGPoint) -> ControlZone {
        point.y < bounds.height * panZoneFraction ? .pan : .rotate
    }

    @objc private func handlePress(_ g: UILongPressGestureRecognizer) {
        switch g.state {
        case .began:
            zone = zone(at: g.location(in: self))
            pinchBase = 0
            grabHaptic.impactOccurred()
            onTouchDown?(zone)
            zoneHaptic.prepare()
        case .changed:
            guard !pinching else { return }
            let now = zone(at: g.location(in: self))
            if now != zone {
                zone = now
                zoneHaptic.selectionChanged()
                onZoneChange?(now)
            }
        case .ended, .failed:
            releaseHaptic.impactOccurred()
            onTouchUp?()
        case .cancelled:
            // The TabView's swipe took over; the finger is still down.
            break
        default:
            break
        }
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        let logScale = pinchBase + log(max(g.scale, 0.01))
        switch g.state {
        case .began, .changed:
            pinching = true
            onPinch?(true, logScale)
        case .ended, .cancelled, .failed:
            pinching = false
            pinchBase = logScale
            onPinch?(false, logScale)
        default:
            break
        }
    }

    @objc private func handleDoubleTap() {
        fitHaptic.impactOccurred()
        onDoubleTap?()
    }

    func gestureRecognizer(_: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
