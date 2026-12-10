import Foundation
import Network
import Combine

/// Sends Gyroglide Motion Protocol v1 frames over UDP to the Bridge.
final class UDPClient: ObservableObject {
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "gyroglide.udp", qos: .userInitiated)

    @Published var sentCount: UInt64 = 0
    @Published var errorCount: UInt64 = 0
    @Published var isConnected = false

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
        connection?.start(queue: queue)
    }

    func disconnect() {
        connection?.cancel()
        connection = nil
        Task { @MainActor in isConnected = false }
    }

    func send(frame: MotionFrame) {
        guard let conn = connection, conn.state == .ready else {
            Task { @MainActor in errorCount += 1 }
            return
        }
        guard let data = MotionFrameCodec.encode(frame) else {
            Task { @MainActor in errorCount += 1 }
            return
        }
        conn.send(content: data, completion: .contentProcessed { [weak self] err in
            Task { @MainActor in
                if err != nil { self?.errorCount += 1 }
                else { self?.sentCount += 1 }
            }
        })
    }
}
