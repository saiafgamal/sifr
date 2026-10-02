import AppKit
import SwiftUI

// Neutral library surfaces follow macOS appearance independently of reader paper.
enum InterfaceStyle {
    static let saveAction = Color(red: 0.76, green: 0.24, blue: 0.07)
    static let sidebar = adaptive(light: 0.96, dark: 0.04)
    static let content = adaptive(light: 1, dark: 0.075)

    private static func adaptive(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light, alpha: 1)
        })
    }
}
