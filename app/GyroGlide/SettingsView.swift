import SwiftUI

/// The settings sheet behind the control page's gear button: choosing a
/// Bridge, and the tuning of the steering.
struct SettingsView: View {
    @Binding var selectedHost: BridgeHost?
    @Binding var isConnected: Bool
    var onConnect: (BridgeHost) -> Void
    var onDone: () -> Void

    var body: some View {
        NavigationStack {
            HostSelectionView(
                selectedHost: $selectedHost, isConnected: $isConnected, onConnect: onConnect
            )
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink("Tuning") { TuningView() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                        .disabled(selectedHost == nil)
                }
            }
        }
    }
}

/// The steering's tunables, persisted on the phone. The control page
/// copies them into `Steering` at every touch-down.
struct TuningView: View {
    @AppStorage(TuningKey.grabGain) private var grabGain = TuningDefault.grabGain
    @AppStorage(TuningKey.tiltMaxSpeed) private var tiltMaxSpeed = TuningDefault.tiltMaxSpeed
    @AppStorage(TuningKey.tiltDeadzone) private var tiltDeadzone = TuningDefault.tiltDeadzone
    @AppStorage(TuningKey.tiltCurve) private var tiltCurve = TuningDefault.tiltCurve
    @AppStorage(TuningKey.tiltFullTilt) private var tiltFullTilt = TuningDefault.tiltFullTilt
    @AppStorage(TuningKey.panSpeed) private var panSpeed = TuningDefault.panSpeed
    @AppStorage(TuningKey.zoomSpeed) private var zoomSpeed = TuningDefault.zoomSpeed

    var body: some View {
        Form {
            Section("Grab and turn") {
                slider("Turn gain", value: $grabGain, in: 0.5...4, format: "%.1f×")
            }
            Section("Tilt for speed") {
                slider("Top speed", value: $tiltMaxSpeed, in: 30...360, format: "%.0f °/s")
                slider("Deadzone", value: $tiltDeadzone, in: 0...10, format: "%.1f°")
                slider(
                    "Full speed at", value: $tiltFullTilt, in: 3...40,
                    format: "%.0f° beyond the deadzone")
                slider("Curve", value: $tiltCurve, in: 1...3, format: "%.1f")
            }
            Section("Fingers") {
                slider("Pan speed", value: $panSpeed, in: 0.1...1, format: "%.2f %%/pt")
                slider("Zoom speed", value: $zoomSpeed, in: 0.001...0.015, format: "%.3f")
            }
            Section {
                Button("Reset to defaults", role: .destructive) {
                    grabGain = TuningDefault.grabGain
                    tiltMaxSpeed = TuningDefault.tiltMaxSpeed
                    tiltDeadzone = TuningDefault.tiltDeadzone
                    tiltCurve = TuningDefault.tiltCurve
                    tiltFullTilt = TuningDefault.tiltFullTilt
                    panSpeed = TuningDefault.panSpeed
                    zoomSpeed = TuningDefault.zoomSpeed
                }
            }
        }
        .navigationTitle("Tuning")
    }

    private func slider(
        _ title: String, value: Binding<Double>, in range: ClosedRange<Double>, format: String
    ) -> some View {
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
}

enum TuningKey {
    static let mode = "steering.mode"
    static let grabGain = "steering.grab.gain"
    static let tiltMaxSpeed = "steering.tilt.maxSpeed"
    static let tiltDeadzone = "steering.tilt.deadzone"
    static let tiltCurve = "steering.tilt.curve"
    static let tiltFullTilt = "steering.tilt.fullTilt"
    static let panSpeed = "steering.finger.panSpeed"
    static let zoomSpeed = "steering.finger.zoomSpeed"
}

enum TuningDefault {
    static let grabGain = 2.0
    static let tiltMaxSpeed = 120.0
    static let tiltDeadzone = 2.0
    static let tiltCurve = 2.0
    static let tiltFullTilt = 10.0
    static let panSpeed = 0.3
    static let zoomSpeed = 0.005
}
