import SwiftUI
import AppKit

enum EQDesignTokens {
    static let panelWidth: CGFloat = 460
    static let panelPadding: CGFloat = 16
    static let panelCornerRadius: CGFloat = 16
    static let sectionSpacing: CGFloat = 12
    static let sliderHeight: CGFloat = 146
    static let sliderWidth: CGFloat = 28
    static let sliderSpacingFive: CGFloat = 28
    static let sliderSpacingTen: CGFloat = 4
    static let curveHeight: CGFloat = 92
    static let valueFieldWidth: CGFloat = 42

    static let accentBlue = Color(red: 0.23, green: 0.56, blue: 1.0)
    static let warningOrange = Color(red: 1.0, green: 0.62, blue: 0.22)
    static let neutralGrid = Color.primary.opacity(0.10)
    static let strongGrid = Color.primary.opacity(0.26)
    static let track = Color.primary.opacity(0.16)
    static let thumb = Color(nsColor: .controlColor)
    static let thumbStroke = Color.primary.opacity(0.20)
    static let secondaryText = Color.secondary
}
