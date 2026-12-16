import SwiftUI

/// The settings sheet behind the control page's gear: the Bridge, the
/// setup guide and, under Advanced, the tuning. A
/// standard grouped list, so it takes the system's look on every iOS.
struct SettingsView: View {
    @ObservedObject var connection: BridgeConnection
    var onShowGuide: () -> Void
    var onDone: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BridgeRows(
                        browser: connection.browser,
                        chosen: connection.chosen,
                        chosenIsReachable: connection.chosen.map(connection.isReachable) ?? false,
                        choose: connection.choose)
                } header: {
                    Text("Your Mac")
                } footer: {
                    Text("Open Gyroglide Bridge on a Mac in the same Wi-Fi.")
                }

                Section {
                    Button("Show the setup guide", action: onShowGuide)
                    NavigationLink("Advanced") { TuningView() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
    }
}

/// The steering's tunables, persisted on the phone. The control page
/// copies them into `Steering` at every touch-down.
struct TuningView: View {
    @AppStorage(TuningKey.grabGain) private var grabGain = TuningDefault.grabGain
    @AppStorage(TuningKey.panSpeed) private var panSpeed = TuningDefault.panSpeed
    @AppStorage(TuningKey.zoomSpeed) private var zoomSpeed = TuningDefault.zoomSpeed

    var body: some View {
        Form {
            Section("Grab and turn") {
                slider("Turn gain", value: $grabGain, in: 0.5...4, format: "%.1f×")
            }
            Section("Fingers") {
                slider("Pan speed", value: $panSpeed, in: 0.1...1, format: "%.2f %%/pt")
                slider("Zoom speed", value: $zoomSpeed, in: 0.001...0.015, format: "%.3f")
            }
            Section {
                Button("Reset to defaults", role: .destructive) {
                    grabGain = TuningDefault.grabGain
                    panSpeed = TuningDefault.panSpeed
                    zoomSpeed = TuningDefault.zoomSpeed
                }
            }
        }
        .navigationTitle("Advanced")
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
    static let grabGain = "steering.grab.gain"
    static let panSpeed = "steering.finger.panSpeed"
    static let zoomSpeed = "steering.finger.zoomSpeed"
}

enum TuningDefault {
    static let grabGain = 2.0
    static let panSpeed = 0.3
    static let zoomSpeed = 0.005
}
