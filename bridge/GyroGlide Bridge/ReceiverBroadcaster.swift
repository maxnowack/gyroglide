//
//  ReceiverBroadcaster.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

/// Sends every frame to each CAD app receiver on this Mac. Each receiver
/// has its own fixed port (`docs/ARCHITECTURE.md` §"Bridge → CAD app
/// receivers"); a receiver that is not running simply gets nothing.
/// Receivers answer on the same socket with view feedback, which is
/// validated and handed to `onFeedback`
/// (docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).
@MainActor
final class ReceiverBroadcaster {
    /// FreeCAD plugin, Rhino plugin.
    nonisolated static let receiverPorts: [UInt16] = [55732, 55733]

    private let host: String
    private let ports: [UInt16]
    private let diagnostics: BridgeDiagnostics

    private(set) var socket: Int32 = -1
    private var destAddrs: [sockaddr_in] = []
    private(set) var isReady = false
    private var readSource: DispatchSourceRead?
    /// Called on the main queue with each valid feedback from a receiver.
    var onFeedback: ((ViewFeedback) -> Void)?

    init(
        host: String = "127.0.0.1", ports: [UInt16] = ReceiverBroadcaster.receiverPorts,
        diagnostics: BridgeDiagnostics
    ) {
        self.host = host
        self.ports = ports
        self.diagnostics = diagnostics
    }

    func start() -> Bool {
        guard !isReady else { return true }

        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else {
            let msg = "Failed to create UDP socket: \(String(cString: strerror(errno)))"
            diagnostics.setError(msg)
            return false
        }
        socket = fd
        debugLog("Broadcaster.start: socket=\(fd)")

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)

        guard host.withCString({ inet_pton(AF_INET, $0, &addr.sin_addr) == 1 }) else {
            let msg = "Invalid host: \(host)"
            diagnostics.setError(msg)
            Darwin.close(fd); socket = -1
            return false
        }
        destAddrs = ports.map { port in
            var dest = addr
            dest.sin_port = CFSwapInt16HostToBig(port)
            return dest
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readFeedback() }
        }
        source.resume()
        readSource = source

        isReady = true
        debugLog("UDP socket ready — \(host):\(ports.map(String.init).joined(separator: ","))")
        return true
    }

    func stop() {
        readSource?.cancel()
        readSource = nil
        if socket >= 0 { Darwin.close(socket); socket = -1 }
        destAddrs = []; isReady = false
        debugLog("UDP socket closed")
    }

    /// Sends the frame to every receiver; true when every send succeeded.
    @discardableResult
    func send(frame: MotionFrame) -> Bool {
        guard isReady, socket >= 0, !destAddrs.isEmpty else { return false }
        guard let payload = MotionFrameCodec.encode(frame) else {
            diagnostics.setError("Failed to encode frame JSON")
            return false
        }

        var allSent = true
        for var addr in destAddrs {
            let sent = payload.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return -1 }
                let len = socklen_t(MemoryLayout<sockaddr_in>.size)
                return withUnsafePointer(to: &addr) { addrPtr in
                    Darwin.sendto(socket, base, payload.count, 0,
                                  UnsafeRawPointer(addrPtr).assumingMemoryBound(to: sockaddr.self), len)
                }
            }
            if sent < 0 {
                let port = CFSwapInt16BigToHost(addr.sin_port)
                diagnostics.setError("UDP sendto error (port \(port)): \(String(cString: strerror(errno)))")
                allSent = false
            }
        }
        return allSent
    }

    /// Reads one datagram; only a well-formed feedback object from a
    /// receiver port on loopback is passed on, re-encoded, never as raw bytes.
    private func readFeedback() {
        var buf = [UInt8](repeating: 0, count: 2048)
        var from = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let n = withUnsafeMutablePointer(to: &from) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                recvfrom(socket, &buf, buf.count, 0, $0, &len)
            }
        }
        guard n > 0 else { return }
        let loopback = from.sin_addr.s_addr == CFSwapInt32HostToBig(INADDR_LOOPBACK)
        let port = CFSwapInt16BigToHost(from.sin_port)
        let feedback = ViewFeedback.decode(Data(bytes: buf, count: n))
        guard loopback, ports.contains(port), let feedback else {
            debugLog("Ignored a datagram on the output socket from port \(port), \(n) bytes")
            return
        }
        onFeedback?(feedback)
    }

    deinit {
        if socket >= 0 { Darwin.close(socket) }
    }

    var isActive: Bool { isReady }
}
