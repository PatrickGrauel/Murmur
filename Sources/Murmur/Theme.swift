import AppKit
import SwiftUI

/// How the panel, the window and the recording pill look.
enum Theme: String, CaseIterable {
    case auto, light, black, glass

    var name: String { rawValue.capitalized }

    /// Nil follows the Mac's own light or dark mode.
    var appearance: NSAppearance? {
        switch self {
        case .auto, .glass: nil
        case .light: NSAppearance(named: .aqua)
        case .black: NSAppearance(named: .darkAqua)
        }
    }

    @MainActor var pillLook: PillLook {
        switch self {
        case .auto: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .black : .light
        case .light: .light
        case .black: .black
        case .glass: .glass
        }
    }
}

/// The surface behind the window's content.
struct ThemeBackground: View {
    let theme: Theme
    var solid = Color.surface

    var body: some View {
        if theme == .glass {
            BehindWindowBlur().overlay(solid.opacity(0.35))
        } else {
            solid
        }
    }
}

/// Blurs what's behind the window, which SwiftUI's own materials don't do.
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
