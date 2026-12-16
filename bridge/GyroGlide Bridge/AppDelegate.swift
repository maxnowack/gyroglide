import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let diagnostics = BridgeDiagnostics()
    lazy var broadcaster = ReceiverBroadcaster(diagnostics: diagnostics)
    lazy var motionGen = SyntheticMotionGenerator(broadcaster: broadcaster, diagnostics: diagnostics)
    lazy var viewDirector: ViewDirector = ViewDirector(broadcaster: broadcaster) { [weak self] feedback in
        self?.iphoneReceiver.sendFeedback(feedback)
    }
    lazy var iphoneReceiver: UDPReceiver = UDPReceiver(port: 55731, diagnostics: diagnostics) { [weak self] frame in
        self?.viewDirector.forward(frame)
    }

    private lazy var debugPanelController: DebugPanelController = {
        DebugPanelController(diagnostics: diagnostics)
    }()

    private var bonjourService: NetService?

    // MARK: - Application Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "antenna.radiowaves.left.and.right",
                               accessibilityDescription: "Gyroglide Bridge")
        }

        let menu = NSMenu(title: "Gyroglide")
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        // Receivers report their pose; the director decides snapping and views.
        broadcaster.onPose = { [weak self] pose, port in
            self?.viewDirector.receive(pose, from: port)
        }

        // Auto-start the output and default to iPhone input
        if broadcaster.start() {
            diagnostics.outputActive = true
            diagnostics.appState = .apiRunning
            // Default source: iPhone (waits for incoming frames)
            motionGen.stop()
            diagnostics.inputSource = .iphone
            diagnostics.appState = .apiRunning
            debugLog("Source: iPhone (default)")
        }

        // Auto-start iPhone receiver (listens on 0.0.0.0:55731)
        if iphoneReceiver.start() {
            debugLog("iPhone receiver ready on 0.0.0.0:55731")
        }

        // Publish Bonjour service so iOS app can auto-discover
        startBonjour()

        debugLog("AppDelegate started")
    }

    // MARK: - Bonjour

    private func startBonjour() {
        bonjourService = NetService(domain: "local.",
                                    type: "_gyroglide._tcp.",
                                    name: "Gyroglide Bridge",
                                    port: Int32(55731))
        bonjourService?.includesPeerToPeer = true
        bonjourService?.publish()
        debugLog("Bonjour: publishing _gyroglide._tcp on port 55731")
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        buildItems(menu)
    }

    func menuDidClose(_ menu: NSMenu) {}

    // MARK: - Menu Items

    private func buildItems(_ m: NSMenu) {
        // Status line
        m.addItem(withTitle: "Status: \(diagnostics.appState.rawValue)",
                  action: nil, keyEquivalent: "").isEnabled = false

        // iPhone connection status line
        if diagnostics.inputSource == .iphone {
            let icon = iphoneReceiver.isReceiving ? "● connected" : "○ waiting…"
            m.addItem(withTitle: "iPhone: \(icon) (\(iphoneReceiver.frameCount) frames)",
                      action: nil, keyEquivalent: "").isEnabled = false
        }

        m.addItem(.separator())

        // Source selection
        let sources: [(String, Selector, BridgeDiagnostics.InputSource)] = [
            ("Zero",      #selector(zeroAct),  .zero),
            ("Sine Rx",   #selector(sineAct),  .sineRx),
            ("Orbit+Pan", #selector(orbitAct), .orbitPan),
            ("iPhone",    #selector(iphoneAct), .iphone),
        ]
        for (title, sel, src) in sources {
            let isActive = diagnostics.inputSource == src
            let displayTitle = isActive ? "\(title) [active]" : title
            let item = m.addItem(withTitle: displayTitle, action: isActive ? nil : sel, keyEquivalent: "")
            item.target = self
            item.isEnabled = !isActive
        }

        m.addItem(.separator())

        // Output toggle
        if diagnostics.outputActive {
            m.addItem(makeItem("CAD App Output: Stop", #selector(stopOut)))
        } else {
            m.addItem(makeItem("CAD App Output: Start", #selector(startOut)))
        }

        m.addItem(.separator())

        // Launch at Login
        if #available(macOS 13.0, *) {
            let on = SMAppService.mainApp.status == .enabled
            m.addItem(makeItem("Launch at Login: \(on ? "On" : "Off")", #selector(togLaunch)))
        }

        m.addItem(.separator())

        // Debug Panel toggle
        let debugItem = makeItem("Debug Panel", #selector(toggleDebugPanel))
        debugItem.state = debugPanelController.window?.isVisible == true ? .on : .off
        m.addItem(debugItem)

        m.addItem(.separator())
        m.addItem(makeItem("Quit", #selector(NSApp.terminate(_:))))
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    // MARK: - Actions

    @objc private func zeroAct()    { activateSource(.zero) }
    @objc private func sineAct()    { activateSource(.sineRx) }
    @objc private func orbitAct()   { activateSource(.orbitPan) }
    @objc private func iphoneAct()  { activateSource(.iphone) }

    @objc private func startOut() {
        if broadcaster.start() {
            diagnostics.outputActive = true
            diagnostics.appState = .apiRunning
        } else {
            diagnostics.appState = .failed
        }
    }

    @objc private func stopOut() {
        motionGen.stop()
        broadcaster.stop()
        diagnostics.outputActive = false
        diagnostics.appState = .inactive
        diagnostics.inputSource = .none
    }

    @objc private func toggleDebugPanel() {
        if debugPanelController.window?.isVisible == true {
            debugPanelController.window?.orderOut(nil)
        } else {
            debugPanelController.show()
        }
    }

    @objc private func togLaunch() {
        if #available(macOS 13.0, *) {
            let on = SMAppService.mainApp.status == .enabled
            try? (on ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register())
        }
    }

    // MARK: - Source Activation

    private func activateSource(_ source: BridgeDiagnostics.InputSource) {
        if !diagnostics.outputActive {
            if broadcaster.start() {
                diagnostics.outputActive = true
                diagnostics.appState = .apiRunning
            } else {
                return
            }
        }

        switch source {
        case .iphone:
            motionGen.stop()
            diagnostics.inputSource = .iphone
            diagnostics.appState = iphoneReceiver.isReceiving ? .sending : .apiRunning
            debugLog("Source: iPhone")

        case .zero, .sineRx, .orbitPan:
            motionGen.stop()
            switch source {
            case .zero:     motionGen.startZero()
            case .sineRx:   motionGen.startSineRx()
            case .orbitPan: motionGen.startOrbitPan()
            default: break
            }
            diagnostics.inputSource = source

        case .none:
            motionGen.stop()
        }
    }
}
