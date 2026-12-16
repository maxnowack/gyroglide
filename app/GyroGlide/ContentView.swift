import SwiftUI

/// Root view: the control page, full screen. The setup guide covers it on
/// first launch; the settings open as a sheet from its gear. There is no
/// page swipe: a sideways swipe on the control surface must never leave it.
struct ContentView: View {
    @StateObject private var connection = BridgeConnection()
    @StateObject private var motionManager = MotionManager()
    private let steering = Steering()

    @AppStorage("setup.completed") private var setupCompleted = false
    @State private var showsSettings = false
    @State private var showsGuide = false
    @State private var isStreaming = false

    var body: some View {
        TouchControlView(
            motionManager: motionManager,
            connection: connection,
            steering: steering,
            isStreaming: $isStreaming,
            showsSettings: $showsSettings
        )
        .sheet(isPresented: $showsSettings) {
            SettingsView(
                connection: connection,
                onShowGuide: {
                    showsSettings = false
                    showsGuide = true
                },
                onDone: { showsSettings = false }
            )
        }
        .fullScreenCover(isPresented: $showsGuide) {
            SetupGuideView(connection: connection) {
                setupCompleted = true
                showsGuide = false
            }
        }
        .onAppear {
            connection.start()
            if !setupCompleted { showsGuide = true }
        }
        .preferredColorScheme(.dark)
    }
}
