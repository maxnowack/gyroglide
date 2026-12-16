import SwiftUI

/// Root view: the control page, full screen. Settings — choosing a Bridge
/// and tuning — live in a sheet behind the gear button, and open on their
/// own while no Bridge is chosen. There is no page swipe: a sideways swipe
/// on the control surface must never leave it.
struct ContentView: View {
    @StateObject private var motionManager = MotionManager()
    @StateObject private var udp = UDPClient()
    private let steering = Steering()

    @State private var selectedHost: BridgeHost?
    @State private var isStreaming = false
    @State private var showsSettings = true

    var body: some View {
        TouchControlView(
            motionManager: motionManager,
            udp: udp,
            steering: steering,
            isStreaming: $isStreaming,
            showsSettings: $showsSettings
        )
        .sheet(isPresented: $showsSettings) {
            SettingsView(
                selectedHost: $selectedHost,
                isConnected: $udp.isConnected,
                onConnect: { host in
                    udp.connect(host: host.hostName, port: host.port)
                    showsSettings = false
                },
                onDone: { showsSettings = false }
            )
            .interactiveDismissDisabled(selectedHost == nil)
        }
        .onDisappear {
            isStreaming = false
            motionManager.stop()
            udp.disconnect()
        }
    }
}
