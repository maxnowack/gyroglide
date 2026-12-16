//
//  ReceiverBroadcaster.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

@MainActor
final class ReceiverBroadcaster {
    private let host: String
    private let port: UInt16
    private let diagnostics: BridgeDiagnostics

    private(set) var socket: Int32 = -1
    private var destAddr: sockaddr_in?
    private(set) var isReady = false

    init(host: String = "127.0.0.1", port: UInt16 = 55732, diagnostics: BridgeDiagnostics) {
        self.host = host
        self.port = port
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
        addr.sin_port = CFSwapInt16HostToBig(port)

        guard host.withCString({ inet_pton(AF_INET, $0, &addr.sin_addr) == 1 }) else {
            let msg = "Invalid host: \(host)"
            diagnostics.setError(msg)
            Darwin.close(fd); socket = -1
            return false
        }
        destAddr = addr

        isReady = true
        debugLog("UDP socket ready — \(host):\(port)")
        return true
    }

    func stop() {
        if socket >= 0 { Darwin.close(socket); socket = -1 }
        destAddr = nil; isReady = false
        debugLog("UDP socket closed")
    }

    @discardableResult
    func send(frame: MotionFrame) -> Bool {
        guard isReady, socket >= 0, var addr = destAddr else { return false }
        guard let payload = MotionFrameCodec.encode(frame) else {
            diagnostics.setError("Failed to encode frame JSON")
            return false
        }

        let sent = payload.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return -1 }
            let len = socklen_t(MemoryLayout<sockaddr_in>.size)
            return withUnsafePointer(to: &addr) { addrPtr in
                Darwin.sendto(socket, base, payload.count, 0,
                              UnsafeRawPointer(addrPtr).assumingMemoryBound(to: sockaddr.self), len)
            }
        }

        if sent < 0 {
            diagnostics.setError("UDP sendto error: \(String(cString: strerror(errno)))")
            return false
        }
        return true
    }

    deinit {
        if socket >= 0 { Darwin.close(socket) }
    }

    var isActive: Bool { isReady }
}
