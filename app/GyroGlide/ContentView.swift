import SwiftUI

/// Root view: TabView with two pages.
/// Page 1: Host selection with Bonjour discovery
/// Page 2: Touch-to-stream control surface
struct ContentView: View {
    @StateObject private var motionManager = MotionManager()
    @StateObject private var udp = UDPClient()
    private let steering = Steering()

    @State private var selectedHost: BridgeHost?
    @State private var isStreaming = false
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            // Page 1: Host / Connect
            HostSelectionView(
                selectedHost: $selectedHost,
                isConnected: $udp.isConnected,
                onConnect: { host in
                    udp.connect(host: host.hostName, port: host.port)
                }
            )
            .tabItem {
                Label("Connect", systemImage: "antenna.radiowaves.left.and.right")
            }
            .tag(0)

            // Page 2: Touch Control
            TouchControlView(
                motionManager: motionManager,
                udp: udp,
                steering: steering,
                isStreaming: $isStreaming,
                selectedTab: $selectedTab
            )
            .tabItem {
                Label("Control", systemImage: "hand.point.up.fill")
            }
            .tag(1)
            .disabled(selectedHost == nil)
        }
        .tabViewStyle(.page)
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .onChange(of: selectedHost) { _, host in
            // Auto-navigate to control page once a host is selected
            if host != nil {
                selectedTab = 1
            }
        }
        .onDisappear {
            if isStreaming { stopEverything() }
            motionManager.stop()
            udp.disconnect()
        }
    }

    private func stopEverything() {
        isStreaming = false
        motionManager.stop()
        udp.disconnect()
    }
}
