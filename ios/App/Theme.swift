import SwiftUI
import UIKit

/// Final's tokens (kit/theme.blood): two inks on three steps of neutral paper, solid one-cell
/// borders, two inks for dithered levels, and three hues. Colors come only from here.
enum Ink {
    static func dyn(_ dark: UInt32, _ light: UInt32, _ a: CGFloat = 1, _ la: CGFloat? = nil) -> Color {
        Color(UIColor { t in
            let v = t.userInterfaceStyle == .dark ? dark : light
            let alpha = t.userInterfaceStyle == .dark ? a : (la ?? a)
            return UIColor(red: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: alpha)
        })
    }

    // The Mac's colours are generated into Tokens.swift (swift ios/gen.swift). Only what a
    // finger needs that a pointer does not is set here: a press must read under the finger.
    static let pressed = dyn(0xfafafa, 0x121212, 0.10, 0.14)
}

/// The type scale (kit/theme.blood's `TEXT_*`), set for a phone held at arm's length: the Mac's
/// 14-point replies are 16 here, and every size follows Dynamic Type from its text style.
enum Face {
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular, _ style: Font.TextStyle = .body) -> Font {
        let name: String = switch weight {
        case .medium: "Geist-Medium"
        case .semibold: "Geist-SemiBold"
        case .bold, .heavy, .black: "Geist-Bold"
        default: "Geist-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }
    static func mono(_ size: CGFloat, _ style: Font.TextStyle = .body) -> Font { .custom("GeistMono-Regular", size: size, relativeTo: style) }
    /// Geist Pixel Square at the size where one of its pixels is one point (38 units an em), for
    /// one role only: the empty chat's title. It stays that size, so its pixels stay whole.
    static let pixelTitle = Font.custom("GeistPixel-Square", fixedSize: 26.31579)

    static let reply = sans(16)
    static let row = sans(16)
    static let line = sans(15, .regular, .subheadline)
    static let secondary = sans(13, .regular, .footnote)
    static let micro = sans(12, .medium, .caption)
    static let code = mono(13.5, .callout)
    static let command = mono(13, .footnote)
}

/// The heights of controls, one a size, the same on Android: a mark in a line of text or on a picture, a
/// small button or a chip, any other button and a field. The least of one with words in it, which grow.
enum Tall {
    static let mini: CGFloat = 28
    static let small: CGFloat = 36
    static let control: CGFloat = 44
}

/// Spacing: the Mac's `INSET`, the transcript's rhythm (16 between its pieces), and the least heights
/// of rows: a section's label, one line (also the least a finger is given), two lines.
enum Space {
    static let inset: CGFloat = 8
    static let item: CGFloat = 16
    static let label: CGFloat = 32
    static let row: CGFloat = 44
    static let tall: CGFloat = 56
    static let column: CGFloat = 16
    /// The most a chat's words and its composer are wide, and the least width that is two columns.
    static let reading: CGFloat = 720
    static let columns: CGFloat = 740
}
