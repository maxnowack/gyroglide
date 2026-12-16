import Foundation
import simd

/// Which way a receiver's camera looks: unit `forward` and `up`, at right
/// angles, in the CAD app's world coordinates (Z up).
struct ViewPose: Equatable, Sendable {
    var forward: SIMD3<Double>
    var up: SIMD3<Double>
}

/// The standard views, "level the horizon" and the snap directions, in the
/// Bridge so the CAD plugins stay thin
/// (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md).
enum ViewMath {
    /// The pose a named standard view turns to, before it is fitted to the
    /// current camera: front looks along +Y, top looks down with +Y up, and
    /// isometric looks from the front, right and top.
    static func standard(_ view: ViewFeedback.View) -> ViewPose {
        switch view {
        case .front: ViewPose(forward: [0, 1, 0], up: [0, 0, 1])
        case .back: ViewPose(forward: [0, -1, 0], up: [0, 0, 1])
        case .left: ViewPose(forward: [1, 0, 0], up: [0, 0, 1])
        case .right: ViewPose(forward: [-1, 0, 0], up: [0, 0, 1])
        case .top: ViewPose(forward: [0, 0, -1], up: [0, 1, 0])
        case .bottom: ViewPose(forward: [0, 0, 1], up: [0, -1, 0])
        case .isometric:
            ViewPose(
                forward: simd_normalize(SIMD3(-1, 1, -1)), up: simd_normalize(SIMD3(-1, 1, 2)))
        }
    }

    /// The current direction with the world's up on screen; looking
    /// straight up or down, the up the nearest world axis instead.
    static func level(_ pose: ViewPose) -> ViewPose {
        let world = SIMD3<Double>(0, 0, 1)
        let projected = world - pose.forward * simd_dot(world, pose.forward)
        if simd_length(projected) < 1e-6 {
            return ViewPose(forward: pose.forward, up: nearestAxisUp(pose.forward, pose.up))
        }
        return ViewPose(forward: pose.forward, up: simd_normalize(projected))
    }

    /// Looking exactly along `forward`, with up on the world axis nearest
    /// the current up.
    static func on(_ forward: SIMD3<Double>, from pose: ViewPose) -> ViewPose {
        ViewPose(forward: forward, up: nearestAxisUp(forward, pose.up))
    }

    /// A direction views snap onto: the six faces and the eight isometric
    /// corners, which all answer to "isometric".
    struct SnapDirection: Equatable, Sendable {
        let view: ViewFeedback.View
        let forward: SIMD3<Double>
    }

    static let snapDirections: [SnapDirection] = {
        let faces: [ViewFeedback.View] = [.front, .back, .left, .right, .top, .bottom]
        var all = faces.map { SnapDirection(view: $0, forward: standard($0).forward) }
        for x in [-1.0, 1.0] {
            for y in [-1.0, 1.0] {
                for z in [-1.0, 1.0] {
                    all.append(
                        SnapDirection(view: .isometric, forward: simd_normalize(SIMD3(x, y, z))))
                }
            }
        }
        return all
    }()

    /// The snap direction within `degrees` of the view direction that is
    /// nearest it, or nil.
    static func nearestSnap(_ pose: ViewPose, within degrees: Double) -> SnapDirection? {
        let limit = cos(degrees * .pi / 180)
        var best: (SnapDirection, Double)?
        for direction in snapDirections {
            let d = simd_dot(pose.forward, direction.forward)
            if d >= limit, d > (best?.1 ?? -.infinity) {
                best = (direction, d)
            }
        }
        return best?.0
    }

    /// Whether `pose` looks within `degrees` of `forward`.
    static func looks(_ pose: ViewPose, within degrees: Double, of forward: SIMD3<Double>) -> Bool {
        simd_dot(pose.forward, forward) >= cos(degrees * .pi / 180)
    }

    private static let worldAxes: [SIMD3<Double>] = [
        [1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1],
    ]

    /// The world axis, projected at right angles to `forward`, that is
    /// nearest `up`.
    private static func nearestAxisUp(_ forward: SIMD3<Double>, _ up: SIMD3<Double>)
        -> SIMD3<Double>
    {
        var best = up
        var bestDot = -Double.infinity
        for axis in worldAxes {
            let projected = axis - forward * simd_dot(axis, forward)
            guard simd_length(projected) > 1e-6 else { continue }
            let candidate = simd_normalize(projected)
            let d = simd_dot(candidate, up)
            if d > bestDot {
                best = candidate
                bestDot = d
            }
        }
        return best
    }
}
