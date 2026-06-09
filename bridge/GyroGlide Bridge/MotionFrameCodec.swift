//
//  MotionFrameCodec.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

enum MotionFrameCodec {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    static func encode(_ frame: MotionFrame) -> Data? {
        try? encoder.encode(frame)
    }

    static func decode(_ data: Data) -> MotionFrame? {
        guard let frame = try? JSONDecoder().decode(MotionFrame.self, from: data) else {
            return nil
        }
        guard frame.magic == MotionFrame.requiredMagic else { return nil }
        guard frame.version == MotionFrame.requiredVersion else { return nil }
        return MotionFrame.create(
            sequence: frame.sequence, timestampNs: frame.timestampNs,
            source: frame.source,
            x: frame.x, y: frame.y, z: frame.z,
            rx: frame.rx, ry: frame.ry, rz: frame.rz,
            buttons: frame.buttons
        )
    }

    static func jsonString(_ frame: MotionFrame) -> String {
        guard let data = encode(frame), let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}
