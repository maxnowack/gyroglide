//
//  BridgeDiagnostics.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation
import Combine

@MainActor
final class BridgeDiagnostics: ObservableObject {
    enum AppState: String, Sendable {
        case inactive, apiRunning, sending, failed
    }

    enum InputSource: String, Sendable {
        case none, zero, sineRx, orbitPan, iphone
    }

    @Published var appState: AppState = .inactive
    @Published var inputSource: InputSource = .none
    @Published var freeCADoutputActive: Bool = false

    @Published var x: Int16 = 0
    @Published var y: Int16 = 0
    @Published var z: Int16 = 0
    @Published var rx: Int16 = 0
    @Published var ry: Int16 = 0
    @Published var rz: Int16 = 0

    @Published var frameCount: UInt64 = 0
    @Published var frameRate: Double = 0.0
    @Published var lastFrameJSON: String = ""
    @Published var lastSendTimestamp: Date?
    @Published var lastError: String? = nil
    @Published var sequence: UInt64 = 0

    private var rateBucket: [Date] = []
    private let rateWindow: TimeInterval = 2.0

    func recordFrame() {
        frameCount += 1
        let now = Date()
        lastSendTimestamp = now
        rateBucket.append(now)
        let cutoff = now - rateWindow
        rateBucket.removeAll { $0 < cutoff }
        if rateBucket.count > 1 {
            let window = rateBucket.last!.timeIntervalSince(rateBucket.first!)
            frameRate = window > 0 ? Double(rateBucket.count - 1) / window : 0
        } else {
            frameRate = 0
        }
    }

    func setAxes(x: Int16, y: Int16, z: Int16, rx: Int16, ry: Int16, rz: Int16) {
        self.x = x; self.y = y; self.z = z
        self.rx = rx; self.ry = ry; self.rz = rz
    }

    func setLastFrameJSON(_ json: String) { lastFrameJSON = json }
    func setError(_ message: String) { lastError = message; appState = .failed }
    func clearError() { lastError = nil }
}
