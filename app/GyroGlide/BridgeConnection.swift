import Combine
import SwiftUI

/// The chosen Bridge, remembered across launches, and whether it can be
/// reached now. It keeps browsing while the App runs: a Bridge counts as
/// reachable only while it is advertised on the network (or was typed in
/// by hand), so the status never claims a Mac that is gone. Lives above
/// every screen (docs/ARCHITECTURE_PRINCIPLES.md §"Navigation and the UI thread").
@MainActor
final class BridgeConnection: ObservableObject {
    let browser = ServiceBrowser()
    let udp = UDPClient()
    @Published private(set) var chosen: BridgeHost?

    private var forwarding = Set<AnyCancellable>()
    private let defaults = UserDefaults.standard

    init() {
        if let hostName = defaults.string(forKey: Key.hostName),
            let name = defaults.string(forKey: Key.name)
        {
            let port = UInt16(clamping: defaults.integer(forKey: Key.port))
            chosen = BridgeHost(
                name: name, hostName: hostName, port: port == 0 ? 55731 : port,
                isManual: defaults.bool(forKey: Key.manual))
        }
        browser.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &forwarding)
        udp.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &forwarding)
        browser.$discoveredHosts.sink { [weak self] hosts in self?.follow(hosts) }
            .store(in: &forwarding)
    }

    /// Starts browsing and reconnects to the remembered Bridge.
    func start() {
        browser.startSearching()
        if let chosen { udp.connect(host: chosen.hostName, port: chosen.port) }
    }

    func choose(_ host: BridgeHost) {
        chosen = host
        defaults.set(host.name, forKey: Key.name)
        defaults.set(host.hostName, forKey: Key.hostName)
        defaults.set(Int(host.port), forKey: Key.port)
        defaults.set(host.isManual, forKey: Key.manual)
        udp.connect(host: host.hostName, port: host.port)
    }

    func isReachable(_ host: BridgeHost) -> Bool {
        udp.isConnected && (host.isManual || browser.discoveredHosts.contains(host))
    }

    var status: StatusPill.State {
        guard let chosen else { return .disconnected }
        return isReachable(chosen) ? .connected(chosen.name) : .searching
    }

    var canSend: Bool { udp.isConnected }

    /// The same Bridge can come back under a new address (DHCP); follow it by name.
    private func follow(_ hosts: [BridgeHost]) {
        guard let chosen, !chosen.isManual,
            let moved = hosts.first(where: { $0.name == chosen.name && $0 != chosen })
        else { return }
        choose(moved)
    }

    private enum Key {
        static let name = "bridge.name"
        static let hostName = "bridge.hostName"
        static let port = "bridge.port"
        static let manual = "bridge.manual"
    }
}
