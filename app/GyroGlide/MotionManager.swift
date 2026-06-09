import CoreMotion
import Foundation
import Combine

/// Wraps CMMotionManager to provide attitude and userAcceleration at 60 Hz.
final class MotionManager: ObservableObject {
    private let motion = CMMotionManager()
    private var timer: DispatchSourceTimer?

    @Published var roll: Double = 0
    @Published var pitch: Double = 0
    @Published var yaw: Double = 0
    @Published var accelX: Double = 0
    @Published var accelY: Double = 0
    @Published var accelZ: Double = 0
    @Published var isRunning = false

    private var calRoll: Double = 0
    private var calPitch: Double = 0

    var isCalibrated: Bool { calRoll != 0 || calPitch != 0 }

    func calibrate() { calRoll = roll; calPitch = pitch }
    func resetCalibration() { calRoll = 0; calPitch = 0 }

    var calibratedRoll: Double { roll - calRoll }
    var calibratedPitch: Double { pitch - calPitch }

    func start() {
        guard motion.isDeviceMotionAvailable else {
            print("Gyroglide: Device motion not available")
            return
        }
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical)

        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: .milliseconds(16))
        t.setEventHandler { [weak self] in
            guard let self, let d = self.motion.deviceMotion else { return }
            let att = d.attitude
            let acc = d.userAcceleration
            Task { @MainActor in
                self.roll = att.roll
                self.pitch = att.pitch
                self.yaw = att.yaw
                self.accelX = acc.x
                self.accelY = acc.y
                self.accelZ = acc.z
            }
        }
        t.resume()
        timer = t
        isRunning = true
    }

    func stop() {
        timer?.cancel(); timer = nil
        motion.stopDeviceMotionUpdates()
        isRunning = false
        roll = 0; pitch = 0; yaw = 0
        accelX = 0; accelY = 0; accelZ = 0
    }
}
