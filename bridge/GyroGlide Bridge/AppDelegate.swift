//
//  AppDelegate.swift
//  Gyroglide Bridge
//
//  Pure AppKit application delegate for menu-bar-only app.
//

import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let diagnostics = BridgeDiagnostics()
    lazy var broadcaster = FreeCADBroadcaster(host: "127.0.0.1", port: 55732, diagnostics: diagnostics)
    lazy var motionGen = SyntheticMotionGenerator(broadcaster: broadcaster, diagnostics: diagnostics)

    // MARK: - Application Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar-only: no dock icon, no window
        NSApp.setActivationPolicy(.accessory)

        // Set up status item in menu bar with dynamically-built menu
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = statusItem.button {
            btn.image = NSImage(systemSymbolName: "antenna.radiowaves.left.and.right",
                               accessibilityDescription: "Gyroglide Bridge")
        }

        // Menu delegate rebuilds items on each open
        let menu = NSMenu(title: "Gyroglide")
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        // Auto-start UDP output
        if broadcaster.start() {
            diagnostics.freeCADoutputActive = true
            diagnostics.appState = .apiRunning
            motionGen.startZero()
        }

        // Periodic status icon update (optional)
        Timer.scheduledTimer(timeInterval: 2.0, target: self,
                             selector: #selector(updateStatusIcon),
                             userInfo: nil, repeats: true)

        debugLog("AppDelegate started")
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        debugLog("menuWillOpen")
        menu.removeAllItems()
        buildItems(menu)
    }

    func menuDidClose(_ menu: NSMenu) {
        debugLog("menuDidClose")
    }

    // MARK: - Menu Items

    private func buildItems(_ m: NSMenu) {
        m.addItem(withTitle: "Status: \(diagnostics.appState.rawValue)",
                  action: nil, keyEquivalent: "").isEnabled = false

        m.addItem(.separator())
        let sources: [(String, Selector, BridgeDiagnostics.InputSource)] = [
            ("Zero",      #selector(zeroAct),  .zero),
            ("Sine Rx",   #selector(sineAct),  .sineRx),
            ("Orbit+Pan", #selector(orbitAct), .orbitPan),
        ]
        for (title, sel, src) in sources {
            m.addItem(makeSourceItem(title, sel, diagnostics.inputSource == src))
        }

        m.addItem(.separator())
        if diagnostics.freeCADoutputActive {
            m.addItem(makeItem("FreeCAD Output: Stop", #selector(stopOut)))
        } else {
            m.addItem(makeItem("FreeCAD Output: Start", #selector(startOut)))
        }

        m.addItem(.separator())
        if #available(macOS 13.0, *) {
            let on = SMAppService.mainApp.status == .enabled
            m.addItem(makeItem("Launch at Login: \(on ? "On" : "Off")", #selector(togLaunch)))
        }

        m.addItem(.separator())
        m.addItem(makeItem("Quit", #selector(NSApp.terminate(_:))))
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    private func makeSourceItem(_ title: String, _ action: Selector, _ isActive: Bool) -> NSMenuItem {
        if isActive {
            let i = NSMenuItem(title: "\(title) [active]", action: nil, keyEquivalent: "")
            i.isEnabled = false
            i.attributedTitle = NSAttributedString(string: "\(title) [active]",
                attributes: [.foregroundColor: NSColor.secondaryLabelColor])
            return i
        }
        return makeItem(title, action)
    }

    // MARK: - Actions

    @objc private func zeroAct()  { startSource(.zero) }
    @objc private func sineAct()  { startSource(.sineRx) }
    @objc private func orbitAct() { startSource(.orbitPan) }

    @objc private func startOut() {
        if broadcaster.start() {
            diagnostics.freeCADoutputActive = true
            diagnostics.appState = .apiRunning
        } else {
            diagnostics.appState = .failed
        }
    }

    @objc private func stopOut() {
        motionGen.stop()
        broadcaster.stop()
        diagnostics.freeCADoutputActive = false
        diagnostics.appState = .inactive
        diagnostics.inputSource = .none
    }

    @objc private func togLaunch() {
        if #available(macOS 13.0, *) {
            let on = SMAppService.mainApp.status == .enabled
            try? (on ? SMAppService.mainApp.unregister() : SMAppService.mainApp.register())
        }
    }

    @objc private func updateStatusIcon() {
        // Could update icon tint based on state in future
    }

    private func startSource(_ s: BridgeDiagnostics.InputSource) {
        if !diagnostics.freeCADoutputActive {
            if broadcaster.start() {
                diagnostics.freeCADoutputActive = true
                diagnostics.appState = .apiRunning
            }
        }
        switch s {
        case .zero:      motionGen.startZero()
        case .sineRx:    motionGen.startSineRx()
        case .orbitPan:  motionGen.startOrbitPan()
        default:         break
        }
    }
}
