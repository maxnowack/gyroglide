import Foundation

/// Listens for Gyroglide Motion Protocol v1 frames from the iOS app over UDP.
/// Binds to 0.0.0.0:55731 (all interfaces) so iPhone can reach it over Wi-Fi.
final class UDPReceiver {
    private let port: UInt16
    private let diagnostics: BridgeDiagnostics
    private let onFrame: (MotionFrame) -> Void

    private var socket: Int32 = -1
    private var source: DispatchSourceRead?
    private(set) var isRunning = false

    var frameCount: UInt64 = 0
    var errorCount: UInt64 = 0
    private var lastFrameTime: Date?
    /// Where the last valid iPhone frame came from; feedback goes back there.
    private var lastSender: (addr: sockaddr_storage, len: socklen_t)?

    /// Whether frames have been received in the last 3 seconds.
    var isReceiving: Bool {
        guard let t = lastFrameTime else { return false }
        return Date().timeIntervalSince(t) < 3.0
    }

    init(port: UInt16 = 55731, diagnostics: BridgeDiagnostics,
         onFrame: @escaping @MainActor (MotionFrame) -> Void) {
        self.port = port
        self.diagnostics = diagnostics
        self.onFrame = onFrame
    }

    @MainActor
    func start() -> Bool {
        guard !isRunning else { return true }

        // Use AF_INET6 socket — on macOS the default IPV6_V6ONLY=0 means
        // this single socket accepts BOTH IPv4 and IPv6 connections.
        // This is critical because Bonjour often resolves the bridge to
        // an IPv6 address on modern networks, and an AF_INET (IPv4-only)
        // socket would silently drop those packets.
        let fd = Darwin.socket(AF_INET6, SOCK_DGRAM, 0)
        guard fd >= 0 else {
            diagnostics.setError("iPhone receiver: socket() failed: \(String(cString: strerror(errno)))")
            return false
        }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        // Bind to [::]:55731 (INADDR6_ANY) — accept packets from any interface
        var addr = sockaddr_in6()
        addr.sin6_family = sa_family_t(AF_INET6)
        addr.sin6_port = CFSwapInt16HostToBig(port)
        addr.sin6_addr = in6addr_any // accept from all interfaces (IPv4 + IPv6)
        addr.sin6_flowinfo = 0
        addr.sin6_scope_id = 0

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                Darwin.bind(fd, sockaddrPtr, socklen_t(MemoryLayout<sockaddr_in6>.size))
            }
        }
        guard bindResult == 0 else {
            diagnostics.setError("iPhone receiver: bind() failed: \(String(cString: strerror(errno)))")
            Darwin.close(fd)
            return false
        }

        socket = fd

        let ds = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue.main)
        ds.setEventHandler { [weak self] in
            self?.handleRead()
        }
        ds.resume()
        source = ds
        isRunning = true
        debugLog("iPhone receiver listening on [::]:\(port) (IPv4+IPv6)")
        return true
    }

    func stop() {
        source?.cancel()
        source = nil
        if socket >= 0 { Darwin.close(socket); socket = -1 }
        isRunning = false
        lastFrameTime = nil
        lastSender = nil
        debugLog("iPhone receiver stopped")
    }

    /// Sends a receiver's feedback to the phone whose frames are arriving,
    /// from the port it sends to, so its UDP flow accepts it
    /// (docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).
    /// Nothing is sent without a frame in the last 3 seconds.
    @MainActor
    func sendFeedback(_ feedback: ViewFeedback) {
        guard socket >= 0, isReceiving, var target = lastSender else { return }
        let payload = feedback.encoded()
        let sent = payload.withUnsafeBytes { raw in
            withUnsafePointer(to: &target.addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.sendto(socket, raw.baseAddress, payload.count, 0, $0, target.len)
                }
            }
        }
        if sent < 0 {
            diagnostics.setError("Feedback to iPhone failed: \(String(cString: strerror(errno)))")
        }
    }

    @MainActor
    private func handleRead() {
        var buf = [UInt8](repeating: 0, count: 65535)
        var addr = sockaddr_storage()
        var addrLen = socklen_t(MemoryLayout<sockaddr_storage>.size)

        let n = withUnsafeMutablePointer(to: &addr) { addrPtr in
            addrPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                recvfrom(socket, &buf, buf.count, 0, sockaddrPtr, &addrLen)
            }
        }
        guard n > 0 else {
            if n == -1 {
                diagnostics.setError("recvfrom error: \(String(cString: strerror(errno)))")
            }
            return
        }

        // Extract sender IP
        let senderIP: String = {
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let sa = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { $0 }
            }
            if getnameinfo(sa, socklen_t(addrLen), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
            return "unknown"
        }()

        let data = Data(bytes: buf, count: n)
        diagnostics.recordPacket(bytes: n, fromIP: senderIP)

        guard let frame = MotionFrameCodec.decode(data) else {
            errorCount += 1
            diagnostics.errorCount += 1
            diagnostics.setError("iPhone: invalid frame from \(senderIP) (\(n) bytes)")
            return
        }

        frameCount += 1
        lastFrameTime = Date()
        lastSender = (addr, addrLen)
        diagnostics.inputSource = .iphone
        diagnostics.setAxes(x: frame.x, y: frame.y, z: frame.z,
                            rx: frame.rx, ry: frame.ry, rz: frame.rz)
        diagnostics.recordFrame()
        diagnostics.logFrame(frame)
        diagnostics.appState = .sending

        // Forward to the CAD app receivers
        onFrame(frame)
    }

    deinit {
        source?.cancel()
        source = nil
        if socket >= 0 { Darwin.close(socket); socket = -1 }
    }
}
