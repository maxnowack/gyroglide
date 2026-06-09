import SwiftUI

/// Page 2: Big touch surface. Touch down → start streaming, lift → stop.
/// Shows live axis values as overlay.
struct TouchControlView: View {
    @ObservedObject var motionManager: MotionManager
    @ObservedObject var udp: UDPClient
    let mapper: MotionMapper

    @Binding var isStreaming: Bool

    // Latest axis values for display
    @State private var dispRX: Int16 = 0
    @State private var dispRY: Int16 = 0
    @State private var dispRZ: Int16 = 0
    @State private var dispX: Int16 = 0
    @State private var dispY: Int16 = 0
    @State private var dispZ: Int16 = 0

    // Streaming state
    @State private var streamingTimer: DispatchSourceTimer?
    @State private var seq: Int32 = 0
    @State private var isTouching = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Touch surface
                Color.black
                    .overlay(
                        VStack(spacing: 4) {
                            if !isTouching {
                                VStack(spacing: 12) {
                                    Image(systemName: "hand.point.up.fill")
                                        .font(.system(size: 48))
                                        .foregroundColor(.white.opacity(0.3))
                                    Text("Touch to Stream")
                                        .font(.title2)
                                        .foregroundColor(.white.opacity(0.5))
                                    Text("Hold phone and tilt to control the 3D view\nLift to stop")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.3))
                                        .multilineTextAlignment(.center)
                                }
                            }

                            if isTouching || isStreaming {
                                VStack(spacing: 8) {
                                    Label("Streaming", systemImage: "dot.radiowaves.left.and.right")
                                        .foregroundColor(.green)
                                        .font(.headline)

                                    // Axis bars
                                    axisBars
                                }
                                .padding(.horizontal)
                            }
                        }
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { _ in
                                if !isTouching {
                                    isTouching = true
                                    startStreamingIfNeeded()
                                }
                            }
                            .onEnded { _ in
                                isTouching = false
                                stopStreamingIfNeeded()
                            }
                    )
            }
        }
        .onDisappear {
            stopStreamingIfNeeded()
        }
    }

    // MARK: - Streaming

    private func startStreamingIfNeeded() {
        guard !isStreaming else { return }
        guard udp.isConnected else {
            // Can't stream without connection
            return
        }
        motionManager.start()
        mapper.reset()
        seq = 0
        isStreaming = true

        var counter: Int32 = 0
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

            let s = OSAtomicIncrement32(&counter)
            let frame = MotionFrame(sequence: UInt32(s), source: "iphone",
                                    rx: m.rx, ry: m.ry, rz: m.rz,
                                    x: m.x, y: m.y, z: m.z)
            udp.send(frame: frame)

            Task { @MainActor in
                dispRX = m.rx; dispRY = m.ry; dispRZ = m.rz
                dispX = m.x; dispY = m.y; dispZ = m.z
                seq = s
            }
        }
        t.resume()
        streamingTimer = t
    }

    private func stopStreamingIfNeeded() {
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
