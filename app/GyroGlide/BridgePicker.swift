import SwiftUI

/// Where the guide's download links point: the latest GitHub release and
/// the install guide's sections (plans/done/RELEASE_1_0.md). The downloads are
/// for the Mac, so they lead to pages, not to the zips; a nil link shows a
/// note instead of a dead link.
enum DownloadLinks {
    private static let repository = "https://github.com/maxnowack/gyroglide"
    static let bridge = URL(string: "\(repository)/releases/latest")
    static let freecad = URL(string: "\(repository)/blob/main/docs/INSTALL.md#freecad")
    static let rhino = URL(string: "\(repository)/blob/main/docs/INSTALL.md#rhino")
}

/// The Bridges found on the network as tappable rows, with the states the
/// search can be in: looking, found, failed. A manual address is offered
/// below them. Used by the setup guide and the settings; the container
/// around the rows is theirs.
struct BridgeRows: View {
    @ObservedObject var browser: ServiceBrowser
    let chosen: BridgeHost?
    /// A value, not a closure: SwiftUI re-renders the rows when it changes.
    let chosenIsReachable: Bool
    let choose: (BridgeHost) -> Void

    @State private var asksForAddress = false
    @State private var address = ""

    var body: some View {
        Group {
            if browser.discoveredHosts.isEmpty {
                if let error = browser.lastError {
                    Label {
                        Text(
                            "Gyroglide can't search your network. Allow Local Network access for Gyroglide in the iOS Settings."
                        )
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(Theme.Typography.caption)
                    .accessibilityHint(error)
                } else {
                    HStack(spacing: Theme.Spacing.m) {
                        ProgressView()
                        Text("Looking for Macs running the Bridge…")
                            .font(Theme.Typography.caption)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                ForEach(browser.discoveredHosts) { host in
                    row(host)
                }
            }
            Button("Enter address manually") { asksForAddress = true }
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.accent)
                .frame(minHeight: Theme.Size.tapTarget)
        }
        .alert("Bridge address", isPresented: $asksForAddress) {
            TextField("IP address or name", text: $address)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Connect") {
                let trimmed = address.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                choose(BridgeHost(name: trimmed, hostName: trimmed, port: 55731, isManual: true))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The address the Bridge shows in its menu on your Mac.")
        }
    }

    private func row(_ host: BridgeHost) -> some View {
        let isChosen = chosen == host
        return Button {
            choose(host)
        } label: {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "desktopcomputer")
                    .accessibilityHidden(true)
                Text(host.name)
                    .font(Theme.Typography.body)
                Spacer()
                if isChosen && chosenIsReachable {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.Colors.positive)
                        .accessibilityLabel("Connected")
                }
            }
            .frame(minHeight: Theme.Size.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
