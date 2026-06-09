import Foundation

/// Canonical 6-DOF motion frame for the Gyroglide protocol.
struct MotionFrame: Codable, Sendable {
    let magic: String
    let version: Int
    let sequence: UInt32
    let timestampNs: UInt64
    let source: String
    var x: Int16
    var y: Int16
    var z: Int16
    var rx: Int16
    var ry: Int16
    var rz: Int16
    var buttons: UInt16

    static let magicValue = "GYROGLIDE"
    static let versionValue = 0
    static let axisMin: Int16 = -350
    static let axisMax: Int16 = 350

    init(sequence: UInt32, source: String, rx: Int16 = 0, ry: Int16 = 0, rz: Int16 = 0,
         x: Int16 = 0, y: Int16 = 0, z: Int16 = 0, buttons: UInt16 = 0) {
        self.magic = Self.magicValue
        self.version = Self.versionValue
        self.sequence = sequence
        self.timestampNs = UInt64(Date().timeIntervalSince1970 * 1_000_000_000)
        self.source = source
        self.rx = Self.clamp(rx)
        self.ry = Self.clamp(ry)
        self.rz = Self.clamp(rz)
        self.x = Self.clamp(x)
        self.y = Self.clamp(y)
        self.z = Self.clamp(z)
        self.buttons = buttons
    }

    static func clamp(_ v: Int16) -> Int16 {
        return max(axisMin, min(axisMax, v))
    }

    /// True if all axes are zero (neutral frame).
    var isNeutral: Bool {
        x == 0 && y == 0 && z == 0 && rx == 0 && ry == 0 && rz == 0
    }
}
