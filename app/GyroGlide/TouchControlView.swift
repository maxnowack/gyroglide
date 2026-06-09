import SwiftUI
import UIKit

/// Page 2: Big touch surface. Touch down → start streaming, lift → stop.
/// Shows live axis values as overlay.
///
/// Uses a UIViewRepresentable touch surface that hooks into UIKit's
/// touchesBegan/touchesEnded — these fire reliably on actual touch up/down
/// without any gesture recognizer that could block the TabView's swipe.
/// The TabView page-swipe and touch-to-stream coexist seamlessly.
struct TouchControlView: View {
    @ObservedObject var motionManager: MotionManager
    @ObservedObject var udp: UDPClient
    let mapper: MotionMapper

    @Binding var isStreaming: Bool
    @Binding var selectedTab: Int

    // Latest axis values for display
    @State private var dispRX: Int16 = 0
    @State private var dispRY: Int16 = 0
    @State private var dispRZ: Int16 = 0
    @State private var dispX: Int16 = 0
    @State private var dispY: Int16 = 0
    @State private var dispZ: Int16 = 0

    // Streaming state
    @State private var streamingTimer: DispatchSourceTimer?
    @State private var seq: UInt64 = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // MARK: - Touch surface (UIViewRepresentable)
                TouchSurfaceView(
                    onTouchDown: {
                        startStreaming()
                    },
                    onTouchUp: {
                        stopStreaming()
                    }
                )
                .overlay(
                    VStack(spacing: 4) {
                        if !isStreaming {
                            VStack(spacing: 12) {
                                Image(systemName: "hand.point.up.fill")
                                    .font(.system(size: 48))
                                    .foregroundColor(.white.opacity(0.3))
                                Text("Touch to Stream")
                                    .font(.title2)
                                    .foregroundColor(.white.opacity(0.5))
                                Text("Hold phone and tilt to control the 3D view"
                                     + "\nLift to stop"
                                     + "\n\n← Swipe right or tap back arrow to return")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.3))
                                    .multilineTextAlignment(.center)
                            }
                        }

                        if isStreaming {
                            VStack(spacing: 8) {
                                Label("Streaming", systemImage: "dot.radiowaves.left.and.right")
                                    .foregroundColor(.green)
                                    .font(.headline)

                                // Axis bars
                                axisBars

                                Text("← Swipe right or tap back arrow")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.4))
                                    .padding(.top, 4)
                            }
                            .padding(.horizontal)
                        }
                    }
                )

                // MARK: - Back button overlay (always visible)
                VStack {
                    HStack {
                        Button {
                            stopStreaming()
                            selectedTab = 0
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Settings")
                                    .font(.system(size: 13))
                            }
                            .foregroundColor(.white.opacity(0.7))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 16)
                        .padding(.top, 8)

                        Spacer()
                    }
                    Spacer()
                }
            }
        }
        .onDisappear {
            stopStreaming()
        }
    }

    // MARK: - Streaming

    private func startStreaming() {
        guard !isStreaming else { return }
        guard udp.isConnected else { return }
        motionManager.start()
        mapper.reset()
        seq = 0
        isStreaming = true
        startTimer()
    }

    private func startTimer() {
        var counter: UInt64 = 0
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: .milliseconds(16))
        t.setEventHandler {
            let roll = motionManager.calibratedRoll
            let pitch = motionManager.calibratedPitch
            let yaw = motionManager.yaw
            let m = mapper.map(roll: roll, pitch: pitch, yaw: yaw,
                               accelX: motionManager.accelX,
                               accelY: motionManager.accelY,
                               accelZ: motionManager.accelZ,
                               useAccel: false)

            counter += 1
            let frame = MotionFrame(sequence: counter, source: "iphone",
                                    rx: m.rx, ry: m.ry, rz: m.rz,
                                    x: m.x, y: m.y, z: m.z)
            udp.send(frame: frame)

            Task { @MainActor in
                dispRX = m.rx; dispRY = m.ry; dispRZ = m.rz
                dispX = m.x; dispY = m.y; dispZ = m.z
                seq = counter
            }
        }
        t.resume()
        streamingTimer = t
    }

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
    }

    // MARK: - Axis Display

    private var axisBars: some View {
        VStack(spacing: 6) {
            axisRow("RX", dispRX, .orange)
            axisRow("RY", dispRY, .orange)
            axisRow("RZ", dispRZ, .orange)
            Divider().background(Color.white.opacity(0.3))
            axisRow("X",  dispX,  .cyan)
            axisRow("Y",  dispY,  .cyan)
            axisRow("Z",  dispZ,  .cyan)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func axisRow(_ label: String, _ value: Int16, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption.monospaced().bold())
                .foregroundColor(color)
                .frame(width: 28, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color)
                        .frame(width: barWidth(Double(value), in: geo.size.width))
                        .offset(x: barOffset(Double(value), in: geo.size.width))
                }
            }
            .frame(height: 6)
            Text("\(value)")
                .font(.caption.monospaced())
                .foregroundColor(.white)
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func barWidth(_ v: Double, in total: Double) -> Double {
        abs(v) / 350.0 * total * 0.5
    }

    private func barOffset(_ v: Double, in total: Double) -> Double {
        total * 0.5 + (v / 350.0 * total * 0.5) - barWidth(v, in: total)
    }
}

// MARK: - UIKit Touch Surface

/// A UIView that uses a UILongPressGestureRecognizer with
/// `shouldRecognizeSimultaneouslyWith` returning `true`, so it coexists
/// with the TabView's internal swipe gesture. Our gesture tracks the full
/// touch lifecycle (.began → .ended) even when the TabView takes over for
/// page navigation — streaming continues through the swipe and only stops
/// when the finger actually lifts.
private struct TouchSurfaceView: UIViewRepresentable {
    let onTouchDown: () -> Void
    let onTouchUp: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.onTouchDown = onTouchDown
        view.onTouchUp = onTouchUp
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        uiView.onTouchDown = onTouchDown
        uiView.onTouchUp = onTouchUp
    }
}

private final class TouchView: UIView, UIGestureRecognizerDelegate {
    var onTouchDown: (() -> Void)?
    var onTouchUp: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        let g = UILongPressGestureRecognizer(target: self, action: #selector(handleGesture(_:)))
        g.minimumPressDuration = 0
        g.cancelsTouchesInView = false
        g.delaysTouchesBegan = false
        g.delegate = self
        addGestureRecognizer(g)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func handleGesture(_ g: UILongPressGestureRecognizer) {
        switch g.state {
        case .began:
            DispatchQueue.main.async { self.onTouchDown?() }
        case .ended, .failed:
            DispatchQueue.main.async { self.onTouchUp?() }
        case .cancelled:
            // TabView swipe took over — do NOT stop streaming.
            break
        default:
            break
        }
    }

    // Allow our long-press gesture to coexist with the TabView's pan/swipe.
    func gestureRecognizer(_: UIGestureRecognizer,
                          shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        return true
    }
}
