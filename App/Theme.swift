import FolioKit
import SwiftUI

/// The web app's dark look: charcoal surfaces, blue actions, warm yellow accents.
enum Theme {
    static let background = Color(hex: 0x202023)
    static let panel = Color(hex: 0x1E1E20)
    static let panelRaised = Color(hex: 0x26262A)
    static let primary = Color(hex: 0x4B8CFF)
    /// Blue text on the page and on grey buttons: `primary` is too dark for small text there (contrast under 4.5).
    static let link = Color(hex: 0x6BA1FF)
    static let accent = Color(hex: 0xF2CA63)
    static let positive = Color(hex: 0x35BE84)
    static let negative = Color(hex: 0xEB707B)
    /// A high risk or price in an analysis: between yellow and red.
    static let orange = Color(hex: 0xF2915F)
    static let text = Color(hex: 0xDEDEE6)
    static let muted = Color(hex: 0x92929D)
    static let border = Color(hex: 0x38383E)
    /// The web buttons: a raised grey with a lighter edge, and the solid blue of the primary button.
    static let buttonFill = Color(hex: 0x2F2F35)
    static let buttonBorder = Color(hex: 0x4A4A53)
    static let primarySolid = Color(hex: 0x2563EB)
    /// The page of a PDF: dark text on white.
    static let paper = Color.white
    static let paperText = Color(hex: 0x1F2329)
    static let paperMuted = Color(hex: 0x5A6270)
    static let paperBorder = Color(hex: 0xD5D9E0)
    /// Behind a popup (the web's `#0009` backdrop).
    static let scrim = Color.black.opacity(0.6)

    static func color(of tone: AnalysisTone) -> Color {
        switch tone {
        case .good: positive
        case .mid: accent
        case .caution: orange
        case .bad: negative
        }
    }

    /// Behind a finding: the panel with a little of its colour (the web mixes in 9%).
    static func tint(of tone: AnalysisTone) -> Color { panel.mix(with: color(of: tone), by: 0.09) }
    /// Behind the line that is being read aloud.
    static let reading = primary.opacity(0.25)

    /// Parts of a whole (the allocation strip), in this order; checked for color blindness on `panel`. Green and red are left out,
    /// because they mean gain and loss. A seventh part and later ones are `muted`.
    private static let series: [Color] = [0x338CED, 0xE76624, 0x00A888, 0xD28E05, 0xE24D8B, 0x9887EF].map { Color(hex: $0) }
    static func series(_ index: Int) -> Color { series.indices.contains(index) ? series[index] : muted }

    static let spacing: CGFloat = 12
    static let cornerRadius: CGFloat = 10
}

extension View {
    /// Charcoal page background for lists and forms (their own background is hidden), with little space between and above the
    /// sections. The page always bounces and can be pulled, also when its content is shorter than the screen.
    func themedScroll() -> some View {
        scrollContentBackground(.hidden).background(Theme.background).scrollBounceBehavior(.always)
            .listSectionSpacing(10)
            .contentMargins(.top, 4, for: .scrollContent)
            .environment(\.defaultMinListHeaderHeight, 28)
    }
}

extension View {
    /// The solid blue main button of a page; white text needs the darker blue.
    func prominentButton() -> some View { buttonStyle(.borderedProminent).tint(Theme.primarySolid) }

    /// A list or form inside a popup: the card shows through, and the rows are a little raised.
    func popupScroll() -> some View {
        scrollContentBackground(.hidden).background(Color.clear).scrollBounceBehavior(.basedOnSize)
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
