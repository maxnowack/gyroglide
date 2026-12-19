import AppKit
import ServiceManagement
import Sparkle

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

    /// Checks the appcast once a day and offers updates in Sparkle's window.
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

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
    private static let setupDoneKey = "setupDone"
    private lazy var setupController: SetupWindowController = {
        let model = SetupModel(
            installer: pluginInstaller,
            isReceiving: { [weak self] in self?.iphoneReceiver.isReceiving ?? false },
            install: { [weak self] targets, done in self?.installPlugins(targets, done: done) })
        let controller = SetupWindowController(model: model)
        controller.onFinish = {
            UserDefaults.standard.set(true, forKey: AppDelegate.setupDoneKey)
            UserDefaults.standard.set(AppDelegate.version, forKey: AppDelegate.pluginOfferKey)
        }
        return controller
    }()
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

        // First start: the setup window. Later versions: offer newer plugins once.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if UserDefaults.standard.bool(forKey: Self.setupDoneKey) {
                offerPluginInstall()
            } else {
                setupController.show()
            }
        }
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
        m.addItem(statusItemLine())

        menuPluginTargets = pluginInstaller.targets()
        let states = menuPluginTargets.map { pluginInstaller.state(of: $0) }
        let actions = menuPluginTargets.indices.filter { PluginInstaller.canInstall(states[$0]) }
        if !actions.isEmpty {
            m.addItem(.separator())
            for index in actions {
                let item = makeItem(
                    Self.pluginTitle(menuPluginTargets[index], states[index]),
                    #selector(installPluginItem(_:)))
                item.tag = index
                item.isEnabled = !installingPlugins
                m.addItem(item)
            }
        }

        m.addItem(.separator())
        m.addItem(makeItem("Set Up Gyroglide…", #selector(openSetup)))
        let update = NSMenuItem(
            title: "Check for Updates…",
            action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
        update.target = updaterController
        update.isEnabled = updaterController.updater.canCheckForUpdates
        m.addItem(update)
        let login = makeItem("Open at Login", #selector(togLaunch))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(login)

        let advanced = NSMenuItem(title: "Advanced", action: nil, keyEquivalent: "")
        advanced.submenu = advancedMenu(states)
        m.addItem(advanced)

        m.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit Gyroglide Bridge", action: #selector(NSApp.terminate(_:)),
            keyEquivalent: "q")
        m.addItem(quit)
    }

    /// The one line that says what the Bridge is doing, in the user's terms.
    private func statusItemLine() -> NSMenuItem {
        let title: String
        let color: NSColor
        var subtitle: String?
        if diagnostics.appState == .failed || !iphoneReceiver.isRunning {
            title = "Another Gyroglide Bridge is running"
            color = .systemRed
        } else if !diagnostics.outputActive {
            title = "Paused"
            color = .systemOrange
        } else if diagnostics.inputSource != .iphone, diagnostics.inputSource != .none {
            title = "Test motion: \(Self.sourceName(diagnostics.inputSource))"
            color = .systemBlue
        } else if iphoneReceiver.isReceiving {
            title = "iPhone connected"
            color = .systemGreen
        } else {
            title = "Waiting for your iPhone"
            color = .tertiaryLabelColor
            // The App sends only while its screen is touched, so a phone
            // that is open and idle looks exactly like no phone at all.
            subtitle = "Touch the screen on your iPhone to connect"
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.subtitle = subtitle
        let config = NSImage.SymbolConfiguration(paletteColors: [color])
            .applying(.init(pointSize: 8, weight: .regular))
        item.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        return item
    }

    private func advancedMenu(_ states: [PluginState]) -> NSMenu {
        let m = NSMenu(title: "Advanced")
        m.autoenablesItems = false
        m.addItem(withTitle: "Input", action: nil, keyEquivalent: "").isEnabled = false
        let sources: [(Selector, BridgeDiagnostics.InputSource)] = [
            (#selector(iphoneAct), .iphone),
            (#selector(zeroAct), .zero),
            (#selector(sineAct), .sineRx),
            (#selector(orbitAct), .orbitPan),
        ]
        for (sel, src) in sources {
            let item = makeItem(Self.sourceName(src), sel)
            item.state = diagnostics.inputSource == src ? .on : .off
            m.addItem(item)
        }
        m.addItem(.separator())
        let output = makeItem(
            "Send to CAD Apps", diagnostics.outputActive ? #selector(stopOut) : #selector(startOut))
        output.state = diagnostics.outputActive ? .on : .off
        m.addItem(output)
        m.addItem(.separator())
        m.addItem(withTitle: "CAD Plugins", action: nil, keyEquivalent: "").isEnabled = false
        if menuPluginTargets.isEmpty {
            m.addItem(withTitle: "No FreeCAD or Rhino found", action: nil, keyEquivalent: "")
                .isEnabled = false
        }
        for (index, target) in menuPluginTargets.enumerated() {
            m.addItem(withTitle: Self.pluginTitle(target, states[index]), action: nil, keyEquivalent: "")
                .isEnabled = false
        }
        m.addItem(.separator())
        let debugItem = makeItem("Debug Panel", #selector(toggleDebugPanel))
        debugItem.state = debugPanelController.window?.isVisible == true ? .on : .off
        m.addItem(debugItem)
        return m
    }

    private static func sourceName(_ source: BridgeDiagnostics.InputSource) -> String {
        switch source {
        case .iphone: return "iPhone"
        case .zero: return "Test: Still"
        case .sineRx: return "Test: Rock"
        case .orbitPan: return "Test: Orbit and Pan"
        case .none: return "None"
        }
    }

    @objc private func openSetup() {
        setupController.show()
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    // MARK: - CAD plugins

    static func pluginTitle(_ target: CADPluginTarget, _ state: PluginState) -> String {
        switch state {
        case .notInstalled: return "Install \(target.name) Plugin…"
        case .current(let version): return "\(target.name) Plugin \(version) ✓"
        case .outdated: return "Update \(target.name) Plugin…"
        case .needsFirstLaunch: return "\(target.name): open it once, then install the plugin"
        case .notBundled: return "\(target.name) Plugin: not included in this build"
        }
    }

    @objc private func installPluginItem(_ sender: NSMenuItem) {
        guard menuPluginTargets.indices.contains(sender.tag) else { return }
        let targets = [menuPluginTargets[sender.tag]]
        installPlugins(targets) { [weak self] failures in
            self?.showInstallResult(targets, failures: failures)
        }
    }

    /// Asks once per Bridge version whether to install or update the plugins
    /// of the CAD apps found on this Mac.
    private func offerPluginInstall() {
        let installer = pluginInstaller
        let pending = installer.targets().filter { PluginInstaller.canInstall(installer.state(of: $0)) }
        let defaults = UserDefaults.standard
        let offered = defaults.string(forKey: Self.pluginOfferKey)
        guard !pending.isEmpty, offered != installer.bundledVersion else { return }
        defaults.set(installer.bundledVersion, forKey: Self.pluginOfferKey)

        let names = PluginInstaller.list(pending.map(\.name))
        let alert = NSAlert()
        alert.messageText = "Install the Gyroglide plugin for \(names)?"
        alert.informativeText =
            "Gyroglide Bridge carries the plugin your CAD app needs to follow your iPhone. "
            + "You can also install it later from the Bridge menu."
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            installPlugins(pending) { [weak self] failures in
                self?.showInstallResult(pending, failures: failures)
            }
        }
    }

    /// Installs off the main queue and reports the failures on it.
    private func installPlugins(
        _ targets: [CADPluginTarget], done: @escaping ([(String, String)]) -> Void
    ) {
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
                done(failures)
            }
        }
    }

    private func showInstallResult(_ targets: [CADPluginTarget], failures: [(String, String)]) {
        let failed = Set(failures.map(\.0))
        let installed = targets.filter { !failed.contains($0.name) }
        let alert = NSAlert()
        if failures.isEmpty {
            let names = PluginInstaller.list(installed.map(\.name))
            alert.messageText = "The Gyroglide plugin for \(names) is installed."
        } else {
            alert.alertStyle = .warning
            let names = PluginInstaller.list(failures.map(\.0))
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
            lines.append("Restart \(PluginInstaller.list(running.map(\.name))) to load it.")
        }
        if !idle.isEmpty {
            lines.append("It loads the next time you open \(PluginInstaller.list(idle.map(\.name))).")
        }
        alert.informativeText = lines.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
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
        let on = SMAppService.mainApp.status == .enabled
        try? on ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register()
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
