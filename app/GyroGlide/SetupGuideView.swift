import SwiftUI

/// The setup guide: opens on first launch and from the settings. Five short
/// pages, each with one primary action: welcome, the Bridge on the Mac, the
/// plugin in the CAD app, choosing the Bridge (with a live check), the gestures.
/// The App cannot see the plugin, since frames flow one way only, so the
/// plugin page instructs rather than checks. Copy names the CAD app
/// generically and FreeCAD only where a step is FreeCAD's own, so a second
/// CAD app adds steps rather than rewrites the guide.
struct SetupGuideView: View {
    @ObservedObject var connection: BridgeConnection
    var onFinish: () -> Void

    @State private var page = Page.welcome

    enum Page: Int, CaseIterable {
        case welcome, bridge, plugin, connect, gestures
    }

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 0) {
                topRow
                pageView
                    .id(page)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                progress
            }
        }
        .animation(Theme.Motion.standard, value: page)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var pageView: some View {
        switch page {
        case .welcome:
            GuidePage(
                systemImage: "cube.transparent",
                title: "Steer your 3D models with your iPhone",
                message:
                    "Turn your phone to turn the model in your CAD app. Works with FreeCAD and Rhino. Three quick steps and you're set.",
                actionTitle: "Get started", action: next
            ) { EmptyView() }
        case .bridge:
            GuidePage(
                systemImage: "macbook",
                title: "Open the Bridge on your Mac",
                message:
                    "Gyroglide Bridge is a small menu bar app. It passes your phone's movement on to your CAD app. Download it on your Mac and drag it to Applications.",
                actionTitle: "Continue", action: next
            ) {
                DownloadRow(title: "Get Gyroglide Bridge", url: DownloadLinks.bridge)
            }
        case .plugin:
            GuidePage(
                systemImage: "puzzlepiece.extension",
                title: "Add the plugin to your CAD app",
                message:
                    "Install the Gyroglide plugin into your CAD app on your Mac. The guide for your CAD app shows each step.",
                actionTitle: "Continue", action: next
            ) {
                VStack(spacing: Theme.Spacing.s) {
                    DownloadRow(title: "Plugin for FreeCAD", url: DownloadLinks.freecad)
                    DownloadRow(title: "Plugin for Rhino", url: DownloadLinks.rhino)
                }
            }
        case .connect:
            GuidePage(
                systemImage: "wifi",
                title: "Connect to your Mac",
                message: "Keep your iPhone and Mac on the same Wi-Fi, then tap your Mac.",
                actionTitle: "Continue",
                actionEnabled: connection.chosen.map(connection.isReachable) ?? false,
                action: next
            ) {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    BridgeRows(
                        browser: connection.browser,
                        chosen: connection.chosen,
                        chosenIsReachable: connection.chosen.map(connection.isReachable) ?? false,
                        choose: connection.choose)
                }
                .padding(Theme.Spacing.l)
                .glassSurface(
                    in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
            }
        case .gestures:
            GuidePage(
                systemImage: "hand.draw",
                title: "How to steer",
                message: "Everything works with one thumb.",
                actionTitle: "Start steering", action: onFinish
            ) {
                VStack(spacing: Theme.Spacing.l) {
                    InstructionRow(
                        systemImage: "rotate.3d", title: "Turn",
                        detail: "Hold the lower area and turn your phone.")
                    InstructionRow(
                        systemImage: "arrow.up.and.down", title: "Zoom",
                        detail: "In the lower area, swipe up to zoom in, down to zoom out.")
                    InstructionRow(
                        systemImage: "hand.point.up.left", title: "Move",
                        detail: "Drag in the upper area.")
                    InstructionRow(
                        systemImage: "rectangle.dashed", title: "Fit all",
                        detail: "Double-tap anywhere.")
                }
                .padding(Theme.Spacing.l)
                .glassSurface(
                    in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
            }
        }
    }

    private var topRow: some View {
        HStack {
            if page != .welcome {
                GlassIconButton(systemImage: "chevron.left", label: "Back", action: back)
            }
            Spacer()
            if page != .gestures {
                Button("Skip", action: onFinish)
                    .glassButtonStyle()
                    .buttonBorderShape(.capsule)
                    .accessibilityHint("Closes the guide. You can open it again in the settings.")
            }
        }
        .frame(minHeight: Theme.Size.tapTarget)
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.top, Theme.Spacing.s)
    }

    private var progress: some View {
        PageDots(count: Page.allCases.count, current: page.rawValue)
            .padding(.bottom, Theme.Spacing.l)
    }

    private func next() {
        if let following = Page(rawValue: page.rawValue + 1) { page = following }
    }

    private func back() {
        if let previous = Page(rawValue: page.rawValue - 1) { page = previous }
    }
}
