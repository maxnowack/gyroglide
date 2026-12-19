import AppKit
import Combine
import CoreImage.CIFilterBuiltins
import ServiceManagement
import SwiftUI

/// Links the setup window points to.
enum SetupLinks {
    static let testFlight = URL(string: "https://testflight.apple.com/join/bvwsE1Rq")!
    static let repository = URL(string: "https://github.com/maxnowack/gyroglide")!
    static let freecad = URL(string: "https://www.freecad.org")!
    static let rhino = URL(string: "https://www.rhino3d.com")!
}

/// State of the setup window: the page, the CAD apps found with their
/// plugin state, an install in progress, and whether the iPhone sends.
@MainActor
final class SetupModel: ObservableObject {
    enum Page: Int, CaseIterable { case welcome, iphone, cadApps, connect }

    @Published var page: Page = .welcome
    @Published private(set) var plugins: [(target: CADPluginTarget, state: PluginState)] = []
    @Published private(set) var installing = false
    @Published private(set) var installMessage: String?
    @Published private(set) var iphoneConnected = false
    @Published var openAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard openAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            try? openAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        }
    }

    private let installer: PluginInstaller
    private let isReceiving: () -> Bool
    private let install: ([CADPluginTarget], @escaping ([(String, String)]) -> Void) -> Void
    private var timer: Timer?
    var onDone: () -> Void = {}

    init(
        installer: PluginInstaller, isReceiving: @escaping () -> Bool,
        install: @escaping ([CADPluginTarget], @escaping ([(String, String)]) -> Void) -> Void
    ) {
        self.installer = installer
        self.isReceiving = isReceiving
        self.install = install
    }

    var pendingInstall: [CADPluginTarget] {
        plugins.filter { PluginInstaller.canInstall($0.state) }.map(\.target)
    }

    /// Reads the CAD apps and the iPhone again, every second while shown.
    func startRefreshing() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func stopRefreshing() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        if !installing {
            plugins = installer.targets().map { ($0, installer.state(of: $0)) }
        }
        // The App sends only while its screen is touched: one frame proves
        // the connection, and letting go must not undo the check.
        iphoneConnected = iphoneConnected || isReceiving()
    }

    func installPlugins() {
        let targets = pendingInstall
        guard !installing, !targets.isEmpty else { return }
        installing = true
        installMessage = nil
        install(targets) { [weak self] failures in
            guard let self else { return }
            installing = false
            refresh()
            if failures.isEmpty {
                let running = targets.filter {
                    !NSRunningApplication.runningApplications(
                        withBundleIdentifier: $0.bundleIdentifier
                    ).isEmpty
                }
                installMessage =
                    running.isEmpty
                    ? "Installed. It loads the next time you open your CAD app."
                    : "Installed. Restart \(PluginInstaller.list(running.map(\.name))) to load it."
            } else {
                installMessage = failures.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
            }
        }
    }
}

/// The window that walks a new user through Gyroglide's three parts.
struct SetupView: View {
    @ObservedObject var model: SetupModel

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.page {
                case .welcome: WelcomePage()
                case .iphone: IPhonePage()
                case .cadApps: CADAppsPage(model: model)
                case .connect: ConnectPage(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(32)

            Divider()
            HStack {
                PageDots(current: model.page.rawValue, count: SetupModel.Page.allCases.count)
                Spacer()
                if model.page != .welcome {
                    Button("Back") { move(-1) }
                }
                if model.page == .connect {
                    Button("Done") { model.onDone() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { move(1) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(width: 560, height: 460)
        .onAppear { model.startRefreshing() }
        .onDisappear { model.stopRefreshing() }
    }

    private func move(_ step: Int) {
        if let page = SetupModel.Page(rawValue: model.page.rawValue + step) {
            model.page = page
        }
    }
}

private struct PageDots: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

private struct PageHeader: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(title).font(.title2.bold())
            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Welcome to Gyroglide").font(.title2.bold())
                Text("Use your iPhone as a 3D mouse: turn the phone, and the model turns with it.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 12) {
                Part(symbol: "iphone", title: "iPhone app", text: "You hold it.")
                Arrow()
                Part(
                    symbol: "menubar.rectangle", title: "This Bridge", text: "Runs in the menu bar."
                )
                Arrow()
                Part(symbol: "cube", title: "CAD plugin", text: "Moves the view.")
            }
            Text("The next steps set up each part.")
                .foregroundStyle(.secondary)
        }
    }

    private struct Part: View {
        let symbol: String
        let title: String
        let text: String

        var body: some View {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title).foregroundStyle(.tint).accessibilityHidden(
                    true)
                Text(title).font(.headline)
                Text(text).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 120)
            .accessibilityElement(children: .combine)
        }
    }

    private struct Arrow: View {
        var body: some View {
            Image(systemName: "arrow.right")
                .foregroundStyle(.tertiary)
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
    }
}

private struct IPhonePage: View {
    var body: some View {
        VStack(spacing: 20) {
            PageHeader(
                symbol: "iphone",
                title: "Get the iPhone app",
                text: "Scan the code with your iPhone's camera to join the beta on TestFlight.")
            QRCode(url: SetupLinks.testFlight)
                .frame(width: 150, height: 150)
                .accessibilityLabel("QR code for the Gyroglide beta on TestFlight")
            Link("testflight.apple.com/join/bvwsE1Rq", destination: SetupLinks.testFlight)
                .font(.callout)
        }
    }
}

private struct QRCode: View {
    let url: URL

    var body: some View {
        if let image = Self.image(for: url) {
            Image(nsImage: image)
                .interpolation(.none)
                .resizable()
        } else {
            Color.clear
        }
    }

    private static func image(for url: URL) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}

private struct CADAppsPage: View {
    @ObservedObject var model: SetupModel

    var body: some View {
        VStack(spacing: 18) {
            PageHeader(
                symbol: "cube",
                title: "Add the plugin to your CAD app",
                text: "Gyroglide works with FreeCAD and Rhino 8 and 9 on the Mac.")
            if model.plugins.isEmpty {
                NoCADApp()
            } else {
                VStack(spacing: 8) {
                    ForEach(model.plugins, id: \.target.name) { entry in
                        PluginRow(name: entry.target.name, state: entry.state)
                    }
                }
                .padding(12)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))

                if !model.pendingInstall.isEmpty {
                    Button(model.installing ? "Installing…" : "Install Plugins") {
                        model.installPlugins()
                    }
                    .controlSize(.large)
                    .disabled(model.installing)
                }
                if let message = model.installMessage {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text("Another CAD app? Pull requests are welcome.")
                Link("GitHub", destination: SetupLinks.repository)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct PluginRow: View {
    let name: String
    let state: PluginState

    var body: some View {
        HStack {
            Text(name).font(.body.weight(.medium))
            Spacer()
            Label(text, systemImage: symbol)
                .foregroundStyle(color)
                .labelStyle(.titleAndIcon)
        }
        .frame(width: 360)
        .accessibilityElement(children: .combine)
    }

    private var text: String {
        switch state {
        case .current: return "Ready"
        case .notInstalled: return "Not installed"
        case .outdated(let installed): return "Update from \(installed)"
        case .needsFirstLaunch: return "Open it once first"
        case .notBundled: return "Not included"
        }
    }

    private var symbol: String {
        switch state {
        case .current: return "checkmark.circle.fill"
        case .notInstalled, .outdated: return "arrow.down.circle"
        case .needsFirstLaunch, .notBundled: return "exclamationmark.circle"
        }
    }

    private var color: Color {
        switch state {
        case .current: return .green
        case .notInstalled, .outdated: return .accentColor
        case .needsFirstLaunch, .notBundled: return .orange
        }
    }
}

private struct NoCADApp: View {
    var body: some View {
        VStack(spacing: 10) {
            Label("No FreeCAD or Rhino found on this Mac.", systemImage: "exclamationmark.circle")
                .foregroundStyle(.orange)
            Text("Install one of them, then come back to this step.")
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Link("Get FreeCAD (free)", destination: SetupLinks.freecad)
                Link("Get Rhino", destination: SetupLinks.rhino)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }
}

private struct ConnectPage: View {
    @ObservedObject var model: SetupModel

    var body: some View {
        VStack(spacing: 22) {
            PageHeader(
                symbol: "wifi",
                title: "Connect your iPhone",
                text:
                    "Open Gyroglide on your iPhone, choose this Mac on the same Wi-Fi, "
                    + "and touch the screen."
            )
            Group {
                if model.iphoneConnected {
                    Label("Your iPhone is connected", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Waiting for your iPhone…").foregroundStyle(.secondary)
                    }
                }
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Start automatically").font(.body.weight(.medium))
                    Text("Open the Bridge when you log in, so your iPhone always finds your Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("Start automatically", isOn: $model.openAtLogin)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .padding(12)
            .frame(width: 420)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
            Text("You find the Bridge in the menu bar.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

/// Shows the setup window; closing it counts as finished.
final class SetupWindowController: NSWindowController, NSWindowDelegate {
    private let model: SetupModel
    var onFinish: () -> Void = {}

    @MainActor
    init(model: SetupModel) {
        self.model = model
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: true)
        window.title = "Set Up Gyroglide"
        window.contentView = NSHostingView(rootView: SetupView(model: model))
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self
        model.onDone = { [weak self] in self?.window?.close() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @MainActor
    func show(from page: SetupModel.Page = .welcome) {
        model.page = page
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onFinish()
    }
}
