import SwiftUI

struct SettingsPage: View {
    @Bindable var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Settings", detail: "How Murmur looks on your Mac.") {}

            VStack(alignment: .leading, spacing: 10) {
                Text("Theme").font(.headline)
                HStack(spacing: 14) {
                    ForEach(Theme.allCases, id: \.self) { theme in
                        ThemeCard(theme: theme, isSelected: settings.theme == theme) { settings.theme = theme }
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show recording pill").font(.headline)
                    Text(settings.showsPill ? "At the bottom of the screen while you speak" : "Only appears if something goes wrong")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Show recording pill", isOn: $settings.showsPill)
                    .toggleStyle(.switch).labelsHidden().tint(.brandCoral)
            }
            .padding(16)
            .modifier(Card())
        }
    }
}

private struct ThemeCard: View {
    let theme: Theme
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 10) {
                ThemePreview(theme: theme)
                    .frame(height: 84)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.12)) }
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(theme.name).font(.headline)
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brandCoral) }
                }
            }
            .padding(10)
            .modifier(Card(isSelected: isSelected, isHovered: isHovered))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var detail: String {
        switch theme {
        case .auto: "Follows your Mac"
        case .light: "Always white"
        case .black: "Always black"
        case .glass: "Translucent"
        }
    }
}

/// The logo on the theme's own surface.
private struct ThemePreview: View {
    let theme: Theme

    var body: some View {
        ZStack {
            switch theme {
            case .auto:
                HStack(spacing: 0) {
                    Color(white: 0.985)
                    Color(white: 0.075)
                }
            case .light: Color(white: 0.985)
            case .black: Color(white: 0.075)
            case .glass:
                LinearGradient(colors: [.orange, .pink, .indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(.black.opacity(0.3))
            }
            if theme == .auto {
                // Dark bars on the light half, light bars on the dark half.
                MarkView(height: 30, color: .brandInk).mask(alignment: .leading) { half }
                MarkView(height: 30, color: .brandIvory).mask(alignment: .trailing) { half }
            } else {
                MarkView(height: 30, color: theme == .light ? .brandInk : .brandIvory)
            }
        }
    }

    private var half: some View { Rectangle().frame(width: 30 * 618 / 540 / 2) }
}
