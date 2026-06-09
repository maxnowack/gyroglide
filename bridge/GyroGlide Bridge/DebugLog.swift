//
//  DebugLog.swift
//  Gyroglide Bridge
//
//  Created by Max Nowack on 09.06.26.
//

import Foundation

private let logFileURL = URL(fileURLWithPath: "/tmp/gyroglide_bridge.log")
private let logQueue = DispatchQueue(label: "gyroglide.debuglog")

func debugLog(_ message: String) {
    let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
    let line = "[Gyroglide] \(timestamp) \(message)\n"
    if let data = line.data(using: .utf8) {
        logQueue.async {
            if let handle = try? FileHandle(forWritingTo: logFileURL) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            } else {
                try? data.write(to: logFileURL, options: .atomic)
            }
        }
    }
}
