import Foundation

/// Canonical 6-DOF motion frame for the Gyroglide protocol (v1).
/// Every axis is a speed in the screen's frame (x right, y up, z toward the viewer):
/// rx/ry/rz in 2 °/s per count, x/y in 1 % of the visible height per second,
/// z in 0.01 zoom e-folds per second (docs/adr/0004-motion-frames-carry-screen-space-velocities.md).
struct MotionFrame: Codable, Sendable {
    let magic: String
    let version: Int
    let sequence: UInt64
    let timestampNs: UInt64
    let source: String
    var x: Int16
    var y: Int16
    var z: Int16
    var rx: Int16
    var ry: Int16
    var rz: Int16
    var buttons: UInt32

    static let magicValue = "GYROGLIDE"
    static let versionValue = 1
    static let axisMin: Int16 = -350
    static let axisMax: Int16 = 350
    /// `buttons` bit 0: fit all, acted on when it rises (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md).
    static let fitAllButton: UInt32 = 1 << 0

    init(sequence: UInt64, source: String, rx: Int16 = 0, ry: Int16 = 0, rz: Int16 = 0,
         x: Int16 = 0, y: Int16 = 0, z: Int16 = 0, buttons: UInt32 = 0) {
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

/// The one-shot view commands of `buttons` bits 1 to 8, in menu order
/// (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md).
enum ViewCommand: UInt32, CaseIterable, Sendable {
    case front = 1, back, left, right, top, bottom, isometric, level

    /// The command's bit in `buttons`.
    var button: UInt32 { 1 << rawValue }

    var title: String {
        switch self {
        case .front: "Front"
        case .back: "Back"
        case .left: "Left"
        case .right: "Right"
        case .top: "Top"
        case .bottom: "Bottom"
        case .isometric: "Isometric"
        case .level: "Level the horizon"
        }
    }
}
