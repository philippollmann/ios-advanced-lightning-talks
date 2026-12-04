import SwiftUI

/// Colors that match the slides.
enum Theme {
    /// #11152A
    static let navy = Color(red: 0x11 / 255, green: 0x15 / 255, blue: 0x2A / 255)
    /// #F26B3A
    static let orange = Color(red: 0xF2 / 255, green: 0x6B / 255, blue: 0x3A / 255)
    /// #5EEAD4
    static let teal = Color(red: 0x5E / 255, green: 0xEA / 255, blue: 0xD4 / 255)
    static let stage = Color.black
    static let stageCorner: CGFloat = 24
}

/// The big orange button (Play, Next round, Pick a photo).
struct BigButtonLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 28, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.navy)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}

extension View {
    func bigButtonStyle() -> some View {
        buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Theme.orange)
    }
}
