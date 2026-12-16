//
//  SyntheticMotionGenerator.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

@MainActor
final class SyntheticMotionGenerator {
    private let broadcaster: ReceiverBroadcaster
    private let diagnostics: BridgeDiagnostics
    private var timer: DispatchSourceTimer?
    private var mode: Mode = .stopped
    private var startTime: Date?
    private var sequence: UInt64 = 0

    enum Mode: String { case stopped, zero, sineRx, orbitPan }
    var currentMode: Mode { mode }

    init(broadcaster: ReceiverBroadcaster, diagnostics: BridgeDiagnostics) {
        self.broadcaster = broadcaster
        self.diagnostics = diagnostics
    }

    func startZero() { changeMode(.zero); debugLog("Gen: zero") }
    func startSineRx() { changeMode(.sineRx); debugLog("Gen: sine rx") }
    func startOrbitPan() { changeMode(.orbitPan); debugLog("Gen: orbit+pan") }

    private func changeMode(_ newMode: Mode) {
        stop()
        mode = newMode
        diagnostics.inputSource = BridgeDiagnostics.InputSource(for: newMode)
        diagnostics.appState = .sending
        startTime = Date()
        startTimer()
    }

    func stop() {
        timer?.cancel(); timer = nil
        if mode != .stopped { sendNeutralFrames(count: 3) }
        mode = .stopped
        diagnostics.inputSource = .none
        diagnostics.appState = .apiRunning
        startTime = nil
        debugLog("Gen: stopped")
    }

    deinit { timer?.cancel() }

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.main)
        t.schedule(deadline: .now(), repeating: .milliseconds(16), leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.tick() }
        t.activate()
        timer = t
    }

    private func tick() {
        let (x, y, z, rx, ry, rz) = computeAxes()
        diagnostics.setAxes(x: x, y: y, z: z, rx: rx, ry: ry, rz: rz)
        let frame = MotionFrame.create(sequence: sequence, source: "synthetic",
                                       x: x, y: y, z: z, rx: rx, ry: ry, rz: rz)
        sequence += 1; diagnostics.sequence = sequence
        diagnostics.recordFrame()
        diagnostics.logFrame(frame)
        diagnostics.appState = .sending
        if !broadcaster.send(frame: frame) {
            debugLog("Gen: SEND FAILED — isReady=\(broadcaster.isReady) socket=\(broadcaster.socket)")
        }
    }

    /// Protocol v1 speeds (docs/adr/0004-motion-frames-carry-screen-space-velocities.md):
    /// rotation counts are 2 °/s, pan counts 1 % of the visible height per second.
    private func computeAxes() -> (Int16, Int16, Int16, Int16, Int16, Int16) {
        let e = startTime.map { Date().timeIntervalSince($0) } ?? 0
        switch mode {
        case .zero, .stopped:
            return (0, 0, 0, 0, 0, 0)
        case .sineRx:
            // Rocks the model about the screen's right axis, about ±38°.
            let rx = Int16(clamping: Int((sin(e * .pi * 0.5) * 30).rounded()))
            return (0, 0, 0, rx, 0, 0)
        case .orbitPan:
            // Turns the model at 30 °/s about the up axis while it circles
            // about a fifth of the visible height on screen.
            return (
                Int16(clamping: Int((cos(e * .pi * 0.3) * 20).rounded())),
                Int16(clamping: Int((sin(e * .pi * 0.3) * 20).rounded())),
                0,
                0,
                15,
                0
            )
        }
    }

    private func sendNeutralFrames(count: Int) {
        for _ in 0..<count {
            let f = MotionFrame.neutral(sequence: sequence)
            sequence += 1; broadcaster.send(frame: f)
        }
    }
}

extension BridgeDiagnostics.InputSource {
    init(for mode: SyntheticMotionGenerator.Mode) {
        switch mode {
        case .zero:     self = .zero
        case .sineRx:   self = .sineRx
        case .orbitPan: self = .orbitPan
        case .stopped:  self = .none
        }
    }
}
