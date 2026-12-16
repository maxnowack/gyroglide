//
//  MotionFrame.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

/// Canonical 6-DOF motion frame for the Gyroglide protocol (v1).
/// Every axis is a speed in the screen's frame (x right, y up, z toward the viewer):
/// rx/ry/rz in 2 °/s per count, x/y in 1 % of the visible height per second,
/// z in 0.01 zoom e-folds per second (docs/adr/0004-motion-frames-carry-screen-space-velocities.md).
struct MotionFrame: Sendable, Codable {
    let magic: String
    let version: Int
    var sequence: UInt64
    var timestampNs: UInt64
    var source: String
    var x: Int16
    var y: Int16
    var z: Int16
    var rx: Int16
    var ry: Int16
    var rz: Int16
    var buttons: UInt32

    static let requiredMagic = "GYROGLIDE"
    static let requiredVersion = 1
    static let axisMin: Int16 = -350
    static let axisMax: Int16 = 350
    /// `buttons` bit 0: fit all, acted on when it rises (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md).
    static let fitAllButton: UInt32 = 1 << 0

    static func create(
        sequence: UInt64, timestampNs: UInt64 = 0,
        source: String = "synthetic",
        x: Int16 = 0, y: Int16 = 0, z: Int16 = 0,
        rx: Int16 = 0, ry: Int16 = 0, rz: Int16 = 0,
        buttons: UInt32 = 0
    ) -> MotionFrame {
        MotionFrame(
            magic: requiredMagic, version: requiredVersion,
            sequence: sequence, timestampNs: timestampNs, source: source,
            x: clamp(x), y: clamp(y), z: clamp(z),
            rx: clamp(rx), ry: clamp(ry), rz: clamp(rz),
            buttons: buttons
        )
    }

    static func neutral(sequence: UInt64 = 0, source: String = "synthetic") -> MotionFrame {
        create(sequence: sequence, source: source)
    }

    private static func clamp(_ value: Int16) -> Int16 {
        Swift.max(axisMin, Swift.min(axisMax, value))
    }
}
