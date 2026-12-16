import Foundation
import simd

/// The two messages between the Bridge and a CAD receiver besides the
/// frames (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md):
/// `orient` tells a receiver which way to turn its view, `pose` tells the
/// Bridge which way the receiver's camera looks.
enum ReceiverMessage {
    /// How far from unit length, and from a right angle, a vector may be.
    static let tolerance = 1e-3

    private struct Wire: Codable {
        let magic: String
        let version: Int
        let type: String
        let forward: [Double]
        let up: [Double]
    }

    /// The datagram that turns a receiver's view onto `pose`.
    static func orient(_ pose: ViewPose) -> Data {
        encode(type: "orient", pose)
    }

    /// The pose a receiver reports, or nil unless the datagram is a
    /// well-formed v1 `pose` whose vectors are finite, of unit length and
    /// at right angles.
    static func decodePose(_ data: Data) -> ViewPose? {
        decode(data, type: "pose")
    }

    /// The pose an `orient` datagram names, under the same checks; what a
    /// receiver applies, kept here so the Bridge's tests pin the contract.
    static func decodeOrient(_ data: Data) -> ViewPose? {
        decode(data, type: "orient")
    }

    static func encodePose(_ pose: ViewPose) -> Data {
        encode(type: "pose", pose)
    }

    private static func encode(type: String, _ pose: ViewPose) -> Data {
        let wire = Wire(
            magic: "GYROGLIDE", version: 1, type: type,
            forward: [pose.forward.x, pose.forward.y, pose.forward.z],
            up: [pose.up.x, pose.up.y, pose.up.z])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(wire)) ?? Data()
    }

    private static func decode(_ data: Data, type: String) -> ViewPose? {
        guard data.count <= 512,
            let wire = try? JSONDecoder().decode(Wire.self, from: data),
            wire.magic == "GYROGLIDE", wire.version == 1, wire.type == type,
            let forward = vector(wire.forward), let up = vector(wire.up),
            abs(simd_dot(forward, up)) <= tolerance
        else { return nil }
        return ViewPose(forward: forward, up: up)
    }

    private static func vector(_ values: [Double]) -> SIMD3<Double>? {
        guard values.count == 3, values.allSatisfy(\.isFinite) else { return nil }
        let v = SIMD3(values[0], values[1], values[2])
        guard abs(simd_length(v) - 1) <= tolerance else { return nil }
        return v
    }
}
