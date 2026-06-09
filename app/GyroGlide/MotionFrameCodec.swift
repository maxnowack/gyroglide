import Foundation

/// Encodes/decodes Gyroglide Motion Protocol v0 JSON frames.
struct MotionFrameCodec: Sendable {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    /// Encode a MotionFrame to JSON Data for sending over UDP.
    static func encode(_ frame: MotionFrame) -> Data? {
        try? encoder.encode(frame)
    }

    /// Decode JSON Data into a MotionFrame, with validation.
    static func decode(_ data: Data) -> MotionFrame? {
        guard let obj = try? JSONDecoder().decode(MotionFrame.self, from: data) else {
            return nil
        }
        guard obj.magic == MotionFrame.magicValue, obj.version == MotionFrame.versionValue else {
            return nil
        }
        return obj
    }
}
