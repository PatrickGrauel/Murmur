import AppKit
import MurmurCore
import SwiftUI

extension Color {
    static let brandInk = Color(white: 0.09)
    static let brandIvory = Color(red: 0.953, green: 0.945, blue: 0.906)
    static let brandCoral = Color(red: 1, green: 0.498, blue: 0.361)
    /// Behind everything in the panel and window.
    static let surface = adaptive(light: NSColor(white: 0.985, alpha: 1), dark: NSColor(white: 0.075, alpha: 1))
    static let sidebar = adaptive(light: NSColor(white: 0.95, alpha: 1), dark: NSColor(white: 0.045, alpha: 1))
    /// Selected segments and message bubbles. Neutral, so coral stays the only accent.
    static let selection = adaptive(light: NSColor(white: 0.38, alpha: 1), dark: NSColor(white: 0.29, alpha: 1))
    /// Coral steps checked for contrast against the light and dark surface.
    static let chartBar = adaptive(light: NSColor(red: 0.839, green: 0.353, blue: 0.227, alpha: 1),
                                   dark: NSColor(red: 0.91, green: 0.412, blue: 0.29, alpha: 1))
    /// One per model, checked for contrast and colour blindness against the cards. Unknown ones are grey.
    static func model(_ id: String) -> Color {
        switch UsageLog.modelIDs.firstIndex(of: id) {
        case 0: chartBar
        case 1: adaptive(light: NSColor(red: 0.165, green: 0.471, blue: 0.839, alpha: 1), dark: NSColor(red: 0.122, green: 0.435, blue: 0.839, alpha: 1))
        case 2: adaptive(light: NSColor(red: 0.102, green: 0.604, blue: 0.439, alpha: 1), dark: NSColor(red: 0.0, green: 0.659, blue: 0.533, alpha: 1))
        case 3: adaptive(light: NSColor(red: 0.353, green: 0.204, blue: 0.722, alpha: 1), dark: NSColor(red: 0.651, green: 0.525, blue: 0.925, alpha: 1))
        case 4: adaptive(light: NSColor(red: 0.788, green: 0.592, blue: 0.0, alpha: 1), dark: NSColor(red: 0.851, green: 0.647, blue: 0.078, alpha: 1))
        default: .gray
        }
    }
    static let brandGold = Color(red: 1, green: 0.773, blue: 0.29)
    /// Gold that stays readable on a light menu bar.
    static let brandDeepGold = Color(red: 0.7, green: 0.46, blue: 0)
}

private func adaptive(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
}

/// A vertical bar; 0 is the top of the mark and 1 the bottom.
struct Bar: Equatable {
    var top: Double
    var bottom: Double

    static func centered(_ height: Double) -> Bar { Bar(top: 0.5 - height / 2, bottom: 0.5 + height / 2) }
}

/// Murmur's mark: five sound bars forming an M. The app icon in Resources uses the same proportions.
enum Mark {
    static let letter = [Bar(top: 0, bottom: 1), Bar(top: 0.13, bottom: 0.6), Bar(top: 0.36, bottom: 0.83),
                         Bar(top: 0.13, bottom: 0.6), Bar(top: 0, bottom: 1)]

    /// A wave running through the bars, which swells with the voice. Without motion only the voice shows.
    static func wave(at time: TimeInterval, level: Double, calm: Bool) -> [Bar] {
        letter.indices.map { index in
            let swing = calm ? 0.5 : 0.5 + 0.5 * sin(time * 7.5 - Double(index) * 1.15)
            let reach = 0.3 + 0.7 * min(1, level * 1.4)
            return .centered(0.2 + 0.8 * reach * (0.25 + 0.75 * swing))
        }
    }

    static let dots = Array(repeating: Bar.centered(0.18), count: 5)

    /// For the menu bar. Without a colour it's a template that follows the menu bar's appearance.
    static func menuBarImage(_ bars: [Bar], color: NSColor? = nil, label: String) -> NSImage {
        let width = 2.2, gap = 1.3, height = 13.0
        let size = NSSize(width: 5 * width + 4 * gap, height: height)
        let image = NSImage(size: size, flipped: true) { _ in
            (color ?? .black).setFill()
            for (index, bar) in bars.enumerated() {
                let rect = NSRect(x: Double(index) * (width + gap), y: bar.top * height,
                                  width: width, height: (bar.bottom - bar.top) * height)
                NSBezierPath(roundedRect: rect, xRadius: width / 2, yRadius: width / 2).fill()
            }
            return true
        }
        image.isTemplate = color == nil
        image.accessibilityDescription = label
        return image
    }
}

extension Bar {
    func mixed(with other: Bar, by share: Double) -> Bar {
        Bar(top: top + (other.top - top) * share, bottom: bottom + (other.bottom - bottom) * share)
    }
}

struct MarkView: View {
    var height: Double
    var color = Color.primary

    var body: some View {
        Canvas { context, size in
            let width = size.height / 6
            let step = (size.width - width) / 4
            for (index, bar) in Mark.letter.enumerated() {
                let rect = CGRect(x: Double(index) * step, y: bar.top * size.height,
                                  width: width, height: (bar.bottom - bar.top) * size.height)
                context.fill(Capsule().path(in: rect), with: .color(index == 2 ? .brandCoral : color))
            }
        }
        .frame(width: height * 618 / 540, height: height)
        .accessibilityHidden(true)
    }
}

/// A key as it's printed on the keyboard.
struct KeyCap: View {
    let label: String

    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(Color.brandInk)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.brandIvory, in: .rect(cornerRadius: 5))
            .background(Color.black.opacity(0.35), in: .rect(cornerRadius: 5).offset(y: 1.5))
    }
}
