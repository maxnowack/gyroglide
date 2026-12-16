import Foundation
import Network
import Combine

/// Sends Gyroglide Motion Protocol v1 frames over UDP to the Bridge.
final class UDPClient: ObservableObject {
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "gyroglide.udp", qos: .userInitiated)

    @Published var isConnected = false

    /// Called on the main queue with each valid feedback the Bridge relays
    /// from a receiver (docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).
    var onFeedback: (@MainActor (ViewFeedback) -> Void)?

    func connect(host: String, port: UInt16) {
        disconnect()
        let params = NWParameters.udp
        let endpoint = NWEndpoint.hostPort(host: .init(host), port: .init(rawValue: port)!)
        connection = NWConnection(to: endpoint, using: params)
        connection?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                self?.isConnected = (state == .ready)
            }
        }
        if let connection { receive(on: connection) }
        connection?.start(queue: queue)
    }

    func disconnect() {
        connection?.cancel()
        connection = nil
        Task { @MainActor in isConnected = false }
    }

    func send(frame: MotionFrame) {
        // A lost frame needs no bookkeeping: the next one, 16 ms later,
        // carries the current speeds again (ADR 0004).
        guard let conn = connection, conn.state == .ready,
            let data = MotionFrameCodec.encode(frame)
        else { return }
        conn.send(content: data, completion: .idempotent)
    }

    /// Reads datagrams from the Bridge until the connection ends; anything
    /// but a well-formed feedback object is ignored.
    private func receive(on conn: NWConnection) {
        conn.receiveMessage { [weak self, weak conn] data, _, _, error in
            if let data, let feedback = ViewFeedback.decode(data), let handler = self?.onFeedback {
                Task { @MainActor in handler(feedback) }
            }
            guard error == nil, let conn, conn.state != .cancelled else { return }
            self?.receive(on: conn)
        }
    }
}
