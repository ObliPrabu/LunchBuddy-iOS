import SwiftUI

/// The small pill at the top right: it shows the mode, and a tap moves on to the next one.
struct AppearanceButton: View {
    @EnvironmentObject private var profile: Profile

    var body: some View {
        Button {
            let all = Appearance.allCases
            profile.appearance = all[(all.firstIndex(of: profile.appearance)! + 1) % all.count]
        } label: {
            Text(label)
                .font(.subheadline.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel("Appearance: \(profile.appearance.title)")
    }

    private var label: String {
        switch profile.appearance {
        case .auto: return "\u{1F317} Auto"
        case .light: return "\u{2600}\u{FE0F} Light"
        case .dark: return "\u{1F319} Dark"
        }
    }
}
