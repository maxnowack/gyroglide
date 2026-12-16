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

    /// Installs the CAD plugins that ship in `Contents/Resources/Plugins`.
    lazy var pluginInstaller = PluginInstaller(
        home: FileManager.default.homeDirectoryForCurrentUser,
        bundledPlugins: Bundle.main.resourceURL?
            .appendingPathComponent("Plugins", isDirectory: true),
        bundledVersion: AppDelegate.version,
        findApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
        run: AppDelegate.runProgram)
    private var menuPluginTargets: [CADPluginTarget] = []
    private var installingPlugins = false
    private static let pluginOfferKey = "pluginOfferVersion"
    static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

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

        // Offer the CAD plugins once per Bridge version, after the menu is up.
        DispatchQueue.main.async { [weak self] in self?.offerPluginInstall() }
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

        addPluginItems(m)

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

    // MARK: - CAD plugins

    private func addPluginItems(_ m: NSMenu) {
        m.addItem(withTitle: "CAD Plugins", action: nil, keyEquivalent: "").isEnabled = false
        menuPluginTargets = pluginInstaller.targets()
        if menuPluginTargets.isEmpty {
            let none = m.addItem(
                withTitle: "No FreeCAD or Rhino found", action: nil, keyEquivalent: "")
            none.isEnabled = false
            return
        }
        for (index, target) in menuPluginTargets.enumerated() {
            let state = pluginInstaller.state(of: target)
            let item = makeItem(Self.pluginTitle(target, state), #selector(installPluginItem(_:)))
            item.tag = index
            item.isEnabled = !installingPlugins && Self.canInstall(state)
            m.addItem(item)
        }
    }

    static func pluginTitle(_ target: CADPluginTarget, _ state: PluginState) -> String {
        switch state {
        case .notInstalled: return "Install \(target.name) Plugin"
        case .current(let version): return "\(target.name) Plugin \(version) ✓"
        case .outdated(let installed):
            return "Update \(target.name) Plugin (\(installed) → \(version))"
        case .needsFirstLaunch: return "\(target.name): open it once, then install the plugin"
        case .notBundled: return "\(target.name) Plugin: not included in this build"
        }
    }

    private static func canInstall(_ state: PluginState) -> Bool {
        switch state {
        case .notInstalled, .outdated: return true
        default: return false
        }
    }

    @objc private func installPluginItem(_ sender: NSMenuItem) {
        guard menuPluginTargets.indices.contains(sender.tag) else { return }
        installPlugins([menuPluginTargets[sender.tag]])
    }

    /// Asks once per Bridge version whether to install or update the plugins
    /// of the CAD apps found on this Mac.
    private func offerPluginInstall() {
        let installer = pluginInstaller
        let pending = installer.targets().filter { Self.canInstall(installer.state(of: $0)) }
        let defaults = UserDefaults.standard
        let offered = defaults.string(forKey: Self.pluginOfferKey)
        guard !pending.isEmpty, offered != installer.bundledVersion else { return }
        defaults.set(installer.bundledVersion, forKey: Self.pluginOfferKey)

        let names = Self.list(pending.map(\.name))
        let alert = NSAlert()
        alert.messageText = "Install the Gyroglide plugin for \(names)?"
        alert.informativeText =
            "Gyroglide Bridge carries the plugin your CAD app needs to follow your iPhone. "
            + "You can also install it later from the Bridge menu."
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            installPlugins(pending)
        }
    }

    private func installPlugins(_ targets: [CADPluginTarget]) {
        guard !installingPlugins, !targets.isEmpty else { return }
        installingPlugins = true
        let installer = pluginInstaller
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var failures: [(String, String)] = []
            for target in targets {
                do {
                    try installer.install(target)
                    debugLog("Plugin installed for \(target.name)")
                } catch {
                    failures.append((target.name, error.localizedDescription))
                    debugLog("Plugin install failed for \(target.name): \(error)")
                }
            }
            DispatchQueue.main.async {
                self?.installingPlugins = false
                self?.showInstallResult(targets, failures: failures)
            }
        }
    }

    private func showInstallResult(_ targets: [CADPluginTarget], failures: [(String, String)]) {
        let failed = Set(failures.map(\.0))
        let installed = targets.filter { !failed.contains($0.name) }
        let alert = NSAlert()
        if failures.isEmpty {
            let names = Self.list(installed.map(\.name))
            alert.messageText = "The Gyroglide plugin for \(names) is installed."
        } else {
            alert.alertStyle = .warning
            let names = Self.list(failures.map(\.0))
            alert.messageText = "The plugin could not be installed for \(names)."
        }
        var lines = failures.map { "\($0.0): \($0.1)" }
        let running = installed.filter { target in
            let apps = NSRunningApplication.runningApplications(
                withBundleIdentifier: target.bundleIdentifier)
            return !apps.isEmpty
        }
        let idle = installed.filter { target in !running.contains(target) }
        if !running.isEmpty {
            lines.append("Restart \(Self.list(running.map(\.name))) to load it.")
        }
        if !idle.isEmpty {
            lines.append("It loads the next time you open \(Self.list(idle.map(\.name))).")
        }
        alert.informativeText = lines.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    /// Runs a program to its end and returns its status and output; called
    /// off the main queue.
    nonisolated static func runProgram(_ url: URL, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = url
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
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
