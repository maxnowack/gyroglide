import SwiftUI

/// Settings: auto-discover Bridges via Bonjour, select one, explain the controls.
struct HostSelectionView: View {
    @StateObject private var browser = ServiceBrowser()
    @Binding var selectedHost: BridgeHost?
    @Binding var isConnected: Bool
    var onConnect: (BridgeHost) -> Void

    @State private var manualIP = ""
    @State private var showManual = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // MARK: - Header
                VStack(spacing: 8) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 40))
                        .foregroundColor(.blue)
                    Text("Gyroglide")
                        .font(.largeTitle.bold())
                    Text("Turn your iPhone into a 3D motion controller for FreeCAD")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                // MARK: - How it works
                VStack(alignment: .leading, spacing: 8) {
                    Label("Hold the lower area and turn the phone to rotate", systemImage: "1.circle")
                    Label("Swipe up or down there to zoom", systemImage: "2.circle")
                    Label("Drag in the upper area to pan", systemImage: "3.circle")
                    Label("Double tap to fit all · settings behind the gear", systemImage: "4.circle")
                }
                .font(.subheadline)
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // MARK: - Discovered Hosts
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Bridge on Network")
                            .font(.headline)
                        Spacer()
                        if browser.isSearching {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Button("Refresh") { browser.startSearching() }
                                .font(.caption)
                        }
                    }

                    if browser.discoveredHosts.isEmpty {
                        if browser.isSearching {
                            Text("Scanning for Gyroglide Bridge…")
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 6) {
                                Text("No Bridge found")
                                    .foregroundColor(.secondary)
                                Text("Make sure the Bridge app is running on your Mac")
                                    .font(.caption)
                                    .foregroundColor(.secondary.opacity(0.6))
                                    .multilineTextAlignment(.center)
                                Button("Scan again") { browser.startSearching() }
                                    .buttonStyle(.bordered)
                                    .padding(.top, 4)
                            }
                            .padding(.vertical, 8)
                        }
                    } else {
                        ForEach(browser.discoveredHosts) { host in
                            Button {
                                selectHost(host)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(host.name).font(.body)
                                        Text("\(host.hostName):\(host.port)")
                                            .font(.caption.monospaced())
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if selectedHost == host && isConnected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                    } else if selectedHost == host {
                                        Image(systemName: "circle")
                                            .foregroundColor(.blue)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(selectedHost == host
                                    ? Color.blue.opacity(0.1)
                                    : Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // MARK: - Manual entry fallback
                DisclosureGroup("Manual IP Entry", isExpanded: $showManual) {
                    HStack {
                        TextField("IP Address", text: $manualIP)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.numbersAndPunctuation)
                            .textFieldStyle(.roundedBorder)
                        Button("Connect") { connectManual() }
                            .buttonStyle(.bordered)
                            .disabled(manualIP.isEmpty)
                    }
                }
                .font(.subheadline)

                // MARK: - Error
                if let err = errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                }

                Spacer()
            }
            .padding()
        }
        .onAppear {
            browser.startSearching()
        }
        .onDisappear {
            browser.stopSearching()
        }
        .onChange(of: browser.selectedHost) { _, host in
            // The browser picks the first Bridge it finds. That connects only
            // while none is chosen; reopening the settings must not reconnect
            // (which closes them).
            if let h = host, selectedHost == nil { selectedHost = h; onConnect(h) }
        }
    }

    private func selectHost(_ host: BridgeHost) {
        selectedHost = host
        browser.selectHost(host)
        onConnect(host)
    }

    private func connectManual() {
        guard !manualIP.isEmpty else { return }
        let host = BridgeHost(name: "Manual (\(manualIP))",
                              hostName: manualIP,
                              port: 55731)
        selectHost(host)
    }
}
