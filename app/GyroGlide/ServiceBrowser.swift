import Foundation
import Network
import Combine

/// Represents a discovered Gyroglide Bridge instance on the local network.
struct BridgeHost: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let hostName: String
    let port: UInt16
    /// Typed in by the user rather than found over Bonjour.
    var isManual = false

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.hostName == rhs.hostName && lhs.port == rhs.port
    }
}

/// Browses for `_gyroglide._tcp` services on the local network using Bonjour/Zeroconf.
@MainActor
final class ServiceBrowser: NSObject, ObservableObject {
    private var browser: NetServiceBrowser?
    private var resolving = Set<NetService>()

    @Published var discoveredHosts: [BridgeHost] = []
    @Published var isSearching = false
    @Published var selectedHost: BridgeHost?

    /// Published when discovery fails or encounters an error.
    @Published var lastError: String?

    private let serviceType = "_gyroglide._tcp."
    private let serviceDomain = "local."

    func startSearching() {
        stopSearching()
        discoveredHosts.removeAll()
        isSearching = true

        let b = NetServiceBrowser()
        b.delegate = self
        b.searchForServices(ofType: serviceType, inDomain: serviceDomain)
        browser = b
    }

    func stopSearching() {
        browser?.stop()
        browser = nil
        for s in resolving { s.stop() }
        resolving.removeAll()
        isSearching = false
    }

    func selectHost(_ host: BridgeHost) {
        selectedHost = host
    }

    /// Convenience: the first discovered host, or nil.
    var firstHost: BridgeHost? { discoveredHosts.first }
}

// MARK: - NetServiceBrowserDelegate

extension ServiceBrowser: NetServiceBrowserDelegate {
    nonisolated func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        Task { @MainActor in
            self.isSearching = true
        }
    }

    nonisolated func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {
        Task { @MainActor in
            self.isSearching = false
        }
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser,
                                        didNotSearch errorDict: [String: NSNumber]) {
        Task { @MainActor in
            self.isSearching = false
            self.lastError = "Bonjour search failed: \(errorDict)"
        }
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser,
                                        didFind service: NetService,
                                        moreComing: Bool) {
        // Resolve to get hostname and port
        service.delegate = self
        service.resolve(withTimeout: 5.0)
        Task { @MainActor in
            self.resolving.insert(service)
        }
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser,
                                        didRemove service: NetService,
                                        moreComing: Bool) {
        Task { @MainActor in
            self.discoveredHosts.removeAll { $0.name == service.name }
            self.resolving.remove(service)
        }
    }
}

// MARK: - NetServiceDelegate

extension ServiceBrowser: NetServiceDelegate {
    nonisolated func netServiceDidResolveAddress(_ service: NetService) {
        guard let hostName = service.hostName else { return }
        let port = UInt16(service.port)
        let host = BridgeHost(name: service.name, hostName: hostName, port: port)

        Task { @MainActor in
            self.resolving.remove(service)
            // Avoid duplicates
            if !self.discoveredHosts.contains(host) {
                self.discoveredHosts.append(host)
                // Auto-select first host
                if self.selectedHost == nil {
                    self.selectedHost = host
                }
            }
        }
    }

    nonisolated func netService(_ service: NetService,
                                 didNotResolve errorDict: [String: NSNumber]) {
        Task { @MainActor in
            self.resolving.remove(service)
            self.lastError = "Bonjour resolve failed for \(service.name): \(errorDict)"
        }
    }
}
