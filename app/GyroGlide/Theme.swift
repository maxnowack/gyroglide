import SwiftUI

/// The App's design tokens (docs/DESIGN.md §"Tokens"). Screens and
/// components read these and nothing else for color, type, spacing, shape
/// and motion.
enum Theme {
    enum Colors {
        /// The control page's backdrop, top to bottom.
        static let backdropTop = Color(red: 0.11, green: 0.13, blue: 0.19)
        static let backdropBottom = Color(red: 0.02, green: 0.02, blue: 0.04)
        /// Text and symbols on the backdrop.
        static let onBackdrop = Color.white
        static let onBackdropSecondary = Color.white.opacity(0.68)
        /// A page dot that is not the current page.
        static let inactiveDot = Color.white.opacity(0.28)
        /// Brand accent: buttons, the active grip zone.
        static let accent = Color(red: 0.36, green: 0.62, blue: 1.0)
        /// Connected.
        static let positive = Color(red: 0.30, green: 0.85, blue: 0.50)
        /// Looking for the Bridge, or not connected.
        static let caution = Color(red: 1.0, green: 0.74, blue: 0.28)
        /// Fallback surface below iOS 26, over the backdrop.
        static let fallbackSurfaceStroke = Color.white.opacity(0.14)
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 36
    }

    enum Radius {
        /// Grip zones and guide cards.
        static let card: CGFloat = 32
        /// Rows and small panels.
        static let row: CGFloat = 16
    }

    enum Typography {
        static let hero = Font.largeTitle.weight(.bold)
        static let title = Font.title2.weight(.semibold)
        static let headline = Font.headline
        static let body = Font.body
        static let caption = Font.subheadline
        static let footnote = Font.footnote
    }

    enum Size {
        /// SF Symbol size on a grip zone and a guide page.
        static let zoneSymbol: CGFloat = 40
        static let heroSymbol: CGFloat = 64
        /// Minimum tap target, per the Human Interface Guidelines.
        static let tapTarget: CGFloat = 44
        static let statusDot: CGFloat = 8
    }

    enum Motion {
        static let standard = Animation.spring(response: 0.3, dampingFraction: 0.8)
        /// The grabbed zone grows by this factor.
        static let activeScale: CGFloat = 1.02
        /// The tint strength of the grabbed zone.
        static let activeTint = 0.35
    }
}
