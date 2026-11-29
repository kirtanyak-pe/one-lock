import SwiftUI

/// Design tokens. Every size, gap, radius and duration in the UI comes from here.
enum T {
    // Spacing (4/8 rhythm)
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let edge: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32

    // Sizes
    static let key: CGFloat = 68
    static let keyGapH: CGFloat = 24
    static let keyGapV: CGFloat = 16
    static let dot: CGFloat = 12
    static let heroIcon: CGFloat = 72
    static let rowIcon: CGFloat = 32
    static let radius: CGFloat = 10
    static let buttonHeight: CGFloat = 36

    // Type
    static let title = Font.system(size: 22, weight: .bold)
    static let label = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 14)
    static let keyFont = Font.system(size: 26, weight: .regular, design: .rounded).monospacedDigit()

    // Colour
    static let keyFill = Color.primary.opacity(0.09)
    static let keyFillPressed = Color.primary.opacity(0.22)
    static let dotRing = Color.primary.opacity(0.45)
    static let error = Color.red

    // Motion
    static let fast: Double = 0.16
    static let mid: Double = 0.28
}
