import SwiftUI

/// fam design tokens — dark-first, warm, one identity colour per game.
/// Follows the swiftui-design-skill rules: SF Symbols for icons (never emoji),
/// serif (New York) for display copy, SF Pro for UI, 8pt spacing grid, 44pt tap targets.
enum HF {
    enum Palette {
        static let background = Color.black
        static let surface = Color(red: 0.08, green: 0.08, blue: 0.08)        // #141414 cards
        static let surfaceRaised = Color(red: 0.12, green: 0.12, blue: 0.12)  // #1F1F1F inputs, keys
        static let hairline = Color.white.opacity(0.08)
        static let textPrimary = Color.white
        static let textSecondary = Color(white: 0.70)
        static let textMuted = Color(white: 0.52)
        static let ember = Color(red: 1.00, green: 0.42, blue: 0.10)          // #FF6B1A primary accent
        static let flame = Color(red: 1.00, green: 0.73, blue: 0.18)          // #FFBA2E streak flame
        static let success = Color(red: 0.33, green: 0.55, blue: 0.31)        // #538D4E
        static let warning = Color(red: 0.71, green: 0.62, blue: 0.23)        // #B59F3B

        // Game identities (hub cards, headers, accents)
        static let firewords = Color(red: 0.33, green: 0.55, blue: 0.31)      // word-game green
        static let deepCuts = Color(red: 0.04, green: 0.45, blue: 0.55)       // deep-sea teal
        static let sketchy = Color(red: 1.00, green: 0.42, blue: 0.10)        // ember orange
        static let fireside = Color(red: 0.84, green: 0.26, blue: 0.20)       // warm red
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    enum Radius {
        static let card: CGFloat = 24
        static let control: CGFloat = 14
        static let key: CGFloat = 6
    }

    enum Typeface {
        static let screenTitle = Font.system(size: 34, weight: .bold)
        static let display = Font.system(size: 28, weight: .semibold, design: .serif)
        static let cardCopy = Font.system(size: 22, weight: .semibold, design: .serif)
        static let heading = Font.system(size: 20, weight: .semibold)
        static let body = Font.system(size: 17)
        static let bodyBold = Font.system(size: 17, weight: .semibold)
        static let caption = Font.system(size: 13, weight: .medium)
        static let number = Font.system(size: 17, weight: .bold, design: .monospaced)
        static let bigNumber = Font.system(size: 34, weight: .bold, design: .rounded)
    }

    static let minTap: CGFloat = 44
}
