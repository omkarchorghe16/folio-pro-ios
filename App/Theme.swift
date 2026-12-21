import SwiftUI

/// The web app's dark look: charcoal surfaces, blue actions, warm yellow accents.
enum Theme {
    static let background = Color(hex: 0x202023)
    static let panel = Color(hex: 0x1E1E20)
    static let panelRaised = Color(hex: 0x26262A)
    static let primary = Color(hex: 0x4B8CFF)
    static let accent = Color(hex: 0xF2CA63)
    static let positive = Color(hex: 0x35BE84)
    static let negative = Color(hex: 0xEB707B)
    static let text = Color(hex: 0xDEDEE6)
    static let muted = Color(hex: 0x92929D)
    static let border = Color(hex: 0x38383E)

    static let spacing: CGFloat = 12
    static let cornerRadius: CGFloat = 10
}

extension View {
    /// Charcoal page background for lists and forms (their own background is hidden). The page always bounces and can be
    /// pulled, also when its content is shorter than the screen.
    func themedScroll() -> some View {
        scrollContentBackground(.hidden).background(Theme.background).scrollBounceBehavior(.always)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
