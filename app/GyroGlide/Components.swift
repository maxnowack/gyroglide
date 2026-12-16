import SwiftUI

// The App's component library (docs/DESIGN.md §"Components"). Screens
// compose these and carry no visual decision of their own.
//
// Liquid Glass: on iOS 26 and later every glass component uses the system
// glass; below it falls back to the ultra-thin material with a hairline.
// That branch lives only in this file.

// MARK: - Glass surface

extension View {
    /// A floating glass surface in `shape`, optionally tinted (the active state).
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false)
        -> some View
    {
        if #available(iOS 26, *) {
            self.glassEffect(Self.glass(tint: tint, interactive: interactive), in: shape)
        } else {
            self.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint { shape.fill(tint.opacity(Theme.Motion.activeTint)) }
                    shape.stroke(Theme.Colors.fallbackSurfaceStroke, lineWidth: 1)
                }
            }
        }
    }

    @available(iOS 26, *)
    private static func glass(tint: Color?, interactive: Bool) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint.opacity(Theme.Motion.activeTint)) }
        if interactive { glass = glass.interactive() }
        return glass
    }

    /// The glass button style: prominent for the one primary action of a page.
    @ViewBuilder
    func glassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26, *) {
            if prominent {
                self.buttonStyle(.glassProminent).tint(Theme.Colors.accent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent).tint(Theme.Colors.accent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

/// Groups glass shapes so they blend as one layer on iOS 26; a plain stack below.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = Theme.Spacing.l
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

// MARK: - Buttons

/// A round glass button with an SF Symbol. Its accessible name is `label`.
struct GlassIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(Theme.Typography.headline)
                .frame(width: Theme.Size.tapTarget, height: Theme.Size.tapTarget)
        }
        .glassButtonStyle()
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
    }
}

/// The one primary action of a page, full width.
struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Typography.headline)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.tapTarget)
        }
        .glassButtonStyle(prominent: true)
        .buttonBorderShape(.capsule)
    }
}

// MARK: - Status

/// The connection's state in the top corner, kept small: a green dot alone
/// when connected, a dot or spinner with a short word otherwise, so the
/// state never rests on the colour alone. Tapping it opens the settings.
struct StatusDot: View {
    enum State: Equatable {
        case connected(String)
        case searching
        case disconnected
    }

    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                mark
                if let word {
                    Text(word)
                        .font(Theme.Typography.footnote)
                        .foregroundStyle(Theme.Colors.onBackdropSecondary)
                        .lineLimit(1)
                }
            }
            .frame(
                minWidth: Theme.Size.tapTarget, minHeight: Theme.Size.tapTarget, alignment: .leading
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens the settings")
    }

    /// The visible word; none when connected.
    private var word: String? {
        switch state {
        case .connected: return nil
        case .searching: return "Searching…"
        case .disconnected: return "Not connected"
        }
    }

    private var spoken: String {
        switch state {
        case .connected(let name): return "Connected to \(name)"
        case .searching: return "Looking for your Mac"
        case .disconnected: return "Not connected"
        }
    }

    @ViewBuilder private var mark: some View {
        switch state {
        case .connected:
            Circle().fill(Theme.Colors.positive)
                .frame(width: Theme.Size.statusDot, height: Theme.Size.statusDot)
        case .searching:
            ProgressView().controlSize(.mini)
        case .disconnected:
            Circle().fill(Theme.Colors.caution)
                .frame(width: Theme.Size.statusDot, height: Theme.Size.statusDot)
        }
    }
}

/// A bare symbol button for a page corner: no surface, secondary colour,
/// still a full tap target. Its accessible name is `label`.
struct CornerIconButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.onBackdropSecondary)
                .frame(
                    width: Theme.Size.tapTarget, height: Theme.Size.tapTarget, alignment: .trailing
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A bare symbol like `CornerIconButton` that opens a menu: the standard
/// views on the control screen. The menu keeps its order, top to bottom.
struct CornerMenu<Content: View>: View {
    let systemImage: String
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            Image(systemName: systemImage)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.onBackdropSecondary)
                .frame(
                    width: Theme.Size.tapTarget, height: Theme.Size.tapTarget, alignment: .trailing
                )
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel(label)
    }
}

/// One area of the control surface: a large glass card with a symbol, a
/// title and a one-line hint. Active while the thumb holds it.
struct GripZone: View {
    let systemImage: String
    let title: String
    let hint: String
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            Image(systemName: systemImage)
                .font(.system(size: Theme.Size.zoneSymbol, weight: .regular))
                .accessibilityHidden(true)
            Text(title)
                .font(Theme.Typography.title)
            Text(hint)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.onBackdropSecondary)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Theme.Colors.onBackdrop)
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSurface(
            in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous),
            tint: isActive ? Theme.Colors.accent : nil
        )
        .scaleEffect(isActive && !reduceMotion ? Theme.Motion.activeScale : 1)
        .animation(Theme.Motion.standard, value: isActive)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

// MARK: - Guide

/// A page of the setup guide: a symbol, a title, a short text, optional
/// content, and the page's primary action pinned to the bottom.
struct GuidePage<Content: View>: View {
    let systemImage: String
    let title: String
    let message: String
    let actionTitle: String
    var actionEnabled = true
    let action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer(minLength: Theme.Spacing.xl)
            Image(systemName: systemImage)
                .font(.system(size: Theme.Size.heroSymbol))
                .foregroundStyle(Theme.Colors.accent)
                .accessibilityHidden(true)
            VStack(spacing: Theme.Spacing.m) {
                Text(title)
                    .font(Theme.Typography.hero)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.onBackdropSecondary)
                    .multilineTextAlignment(.center)
            }
            content
            Spacer(minLength: Theme.Spacing.xl)
            PrimaryButton(title: actionTitle, action: action)
                .disabled(!actionEnabled)
        }
        .foregroundStyle(Theme.Colors.onBackdrop)
        .padding(Theme.Spacing.xl)
    }
}

/// A download link, or the plain note that it arrives with the first release.
struct DownloadRow: View {
    let title: String
    let url: URL?

    var body: some View {
        if let url {
            Link(destination: url) {
                Label(title, systemImage: "arrow.down.circle")
                    .font(Theme.Typography.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.tapTarget)
            }
            .glassButtonStyle()
            .buttonBorderShape(.capsule)
        } else {
            Label("The download link arrives with the first release.", systemImage: "clock")
                .font(Theme.Typography.footnote)
                .foregroundStyle(Theme.Colors.onBackdropSecondary)
        }
    }
}

/// One instruction with its symbol, as a row on a glass panel.
struct InstructionRow: View {
    let systemImage: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.l) {
            Image(systemName: systemImage)
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.Colors.accent)
                .frame(width: Theme.Size.tapTarget)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(title).font(Theme.Typography.headline)
                Text(detail)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.onBackdropSecondary)
                    // Wraps instead of ending in "…" when the page is short.
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Where the user is in a sequence of pages; read out as "Step n of m".
struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Theme.Colors.onBackdrop : Theme.Colors.inactiveDot)
                    .frame(
                        width: i == current ? Theme.Spacing.xl : Theme.Spacing.s,
                        height: Theme.Spacing.s)
            }
        }
        .animation(Theme.Motion.standard, value: current)
        .accessibilityElement()
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

/// The dark gradient every full-screen page sits on.
struct Backdrop: View {
    var body: some View {
        LinearGradient(
            colors: [Theme.Colors.backdropTop, Theme.Colors.backdropBottom],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
