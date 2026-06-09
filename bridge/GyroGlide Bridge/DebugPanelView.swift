//
//  DebugPanelView.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import AppKit
import SwiftUI

// MARK: - Debug Panel (SwiftUI)

struct DebugPanelView: View {
    @ObservedObject var diagnostics: BridgeDiagnostics

    private let axisLabels = ["X", "Y", "Z", "Rx", "Ry", "Rz"]
    private let axisRange: ClosedRange<Int16> = -350...350
    private let barWidth: CGFloat = 200

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // ── Header: Connection Status ──
                headerSection
                    .padding(.bottom, 12)

                Divider()

                // ── Stats Row ──
                statsSection
                    .padding(.vertical, 12)

                Divider()

                // ── Axis Values ──
                axisSection
                    .padding(.vertical, 12)

                Divider()

                // ── Last Frame JSON ──
                jsonSection
                    .padding(.vertical, 12)

                Divider()

                // ── Frame History ──
                historySection
                    .padding(.top, 12)
                    .padding(.bottom, 4)
            }
            .padding(16)
        }
        .frame(minWidth: 520, minHeight: 700)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            // Connection dot
            Circle()
                .fill(connectionColor)
                .frame(width: 14, height: 14)
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(connectionLabel)
                    .font(.system(size: 13, weight: .semibold))
                Text("Source: \(diagnostics.inputSource.rawValue)")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if diagnostics.inputSource == .iphone {
                HStack(spacing: 4) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 10))
                    Text("\(String(format: "%.1f", diagnostics.frameRate)) Hz")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.secondary.opacity(0.1))
                )
            }
        }
    }

    private var connectionColor: Color {
        switch diagnostics.inputSource {
        case .iphone:
            guard let ts = diagnostics.lastSendTimestamp else { return .red }
            return Date().timeIntervalSince(ts) < 3.0 ? .green : .orange
        case .zero, .sineRx, .orbitPan:
            return .blue
        case .none:
            return .gray
        }
    }

    private var connectionLabel: String {
        switch diagnostics.inputSource {
        case .iphone:
            guard let ts = diagnostics.lastSendTimestamp else { return "iPhone: Waiting…" }
            return Date().timeIntervalSince(ts) < 3.0
                ? "iPhone: Connected"
                : "iPhone: Disconnected"
        case .zero:
            return "Synthetic: Zero"
        case .sineRx:
            return "Synthetic: Sine Rx"
        case .orbitPan:
            return "Synthetic: Orbit+Pan"
        case .none:
            return "Inactive"
        }
    }

    // MARK: - Stats

    private var statsSection: some View {
        HStack(spacing: 0) {
            statCell(label: "Frames", value: "\(diagnostics.frameCount)")
            Divider().frame(height: 32)
            statCell(label: "Rate", value: "\(String(format: "%.1f", diagnostics.frameRate)) Hz")
            Divider().frame(height: 32)
            statCell(label: "Errors", value: "\(diagnostics.errorCount)")
            if let err = diagnostics.lastError {
                Divider().frame(height: 32)
                statCell(label: "Last Error", value: err)
                    .foregroundColor(.red)
            }
        }
    }

    private func statCell(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Axis Bars

    private var axisSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Current Axes")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.bottom, 4)

            ForEach(0..<6, id: \.self) { i in
                axisBar(index: i)
            }
        }
    }

    private func axisBar(index: Int) -> some View {
        let value = axisValue(index)
        let label = axisLabels[index]
        let fraction = Double(value) / Double(axisRange.upperBound)
        // Bar fills from center — positive goes right, negative goes left
        let barFraction = abs(fraction)
        let isPositive = value >= 0

        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 28, alignment: .trailing)

            ZStack(alignment: .leading) {
                // Track
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: barWidth, height: 14)

                // Center line
                Rectangle()
                    .fill(Color.primary.opacity(0.2))
                    .frame(width: 1, height: 14)
                    .position(x: barWidth / 2, y: 7)

                // Filled bar
                if barFraction > 0.005 {
                    let fillWidth = barWidth * barFraction
                    RoundedRectangle(cornerRadius: 2)
                        .fill(axisColor(value))
                        .frame(width: fillWidth, height: 10)
                        .position(
                            x: isPositive ? barWidth / 2 + fillWidth / 2 : barWidth / 2 - fillWidth / 2,
                            y: 7
                        )
                }
            }
            .frame(width: barWidth, height: 14)

            Text("\(value)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(.primary)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private func axisValue(_ index: Int) -> Int16 {
        switch index {
        case 0: return diagnostics.x
        case 1: return diagnostics.y
        case 2: return diagnostics.z
        case 3: return diagnostics.rx
        case 4: return diagnostics.ry
        case 5: return diagnostics.rz
        default: return 0
        }
    }

    private func axisColor(_ value: Int16) -> Color {
        let absVal = abs(value)
        if absVal < 50 { return .green }
        if absVal < 150 { return .orange }
        return .red
    }

    // MARK: - JSON Display

    private var jsonSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Last Frame JSON")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if !diagnostics.lastFrameJSON.isEmpty {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(diagnostics.lastFrameJSON, forType: .string)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundColor(.accentColor)
                }
            }

            ScrollView(.horizontal, showsIndicators: true) {
                Text(diagnostics.lastFrameJSON.isEmpty ? "—" : diagnostics.lastFrameJSON)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.primary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(NSColor.textBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.primary.opacity(0.1), lineWidth: 1)
            )
        }
    }

    // MARK: - Frame History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Frame History")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(diagnostics.frameLog.count) entries")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            if diagnostics.frameLog.isEmpty {
                Text("No frames received yet.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(diagnostics.frameLog.reversed()) { entry in
                        FrameLogRow(entry: entry)
                            .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
                            .listRowSeparator(.visible)
                    }
                }
                .listStyle(.plain)
                .frame(minHeight: 200, maxHeight: 300)
                .cornerRadius(6)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )
            }
        }
    }
}

// MARK: - Frame Log Row

struct FrameLogRow: View {
    let entry: FrameLogEntry

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    var body: some View {
        HStack(spacing: 8) {
            Text("#\(entry.id)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 60, alignment: .trailing)

            Text(Self.formatter.string(from: entry.timestamp))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .leading)

            Text(entry.source)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(sourceColor(entry.source))
                .frame(width: 60, alignment: .leading)

            Text("x:\(entry.x)  y:\(entry.y)  z:\(entry.z)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.primary)
                .frame(width: 150, alignment: .leading)

            Text("rx:\(entry.rx)  ry:\(entry.ry)  rz:\(entry.rz)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.primary)
                .frame(width: 150, alignment: .leading)
        }
        .padding(.vertical, 1)
    }

    private func sourceColor(_ source: String) -> Color {
        source == "iphone" ? .blue : .secondary
    }
}

// MARK: - Window Controller

final class DebugPanelController: NSWindowController {
    private let diagnostics: BridgeDiagnostics
    private let windowDelegate = WindowDelegate()

    init(diagnostics: BridgeDiagnostics) {
        self.diagnostics = diagnostics

        let hostingView = NSHostingView(rootView: DebugPanelView(diagnostics: diagnostics))
        hostingView.sizingOptions = [.preferredContentSize]

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 760),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: true
        )
        window.title = "Gyroglide Bridge — Debug Panel"
        window.contentView = hostingView
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("DebugPanelWindow")

        // Close hides instead of closing (so we can reuse)
        window.delegate = windowDelegate

        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Ensures the window hides on close instead of deallocating.
private final class WindowDelegate: NSObject, NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}
