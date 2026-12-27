import MurmurCore
import SwiftUI

/// The bars in the recording pill. They ripple outwards with the voice, sway while Claude works,
/// and settle into the Murmur mark when the text is in.
struct VoiceBars: View {
    enum Motion { case voice(LevelMeter), working, done }

    let motion: Motion
    var color = Color.brandIvory
    @State private var field = BarField()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let barWidth = 2.0, gap = 2.0, height = 14.0

    var body: some View {
        TimelineView(.animation) { _ in
            let bars = field.step(to: ProcessInfo.processInfo.systemUptime, motion: motion, calm: reduceMotion)
            Canvas { context, size in
                for (index, bar) in bars.enumerated() where bar.opacity > 0.01 {
                    let height = max(Self.barWidth, (bar.bottom - bar.top) * size.height)
                    let middle = (bar.top + bar.bottom) / 2 * size.height
                    let rect = CGRect(x: Double(index) * (Self.barWidth + Self.gap), y: middle - height / 2,
                                      width: Self.barWidth, height: height)
                    context.fill(
                        Capsule().path(in: rect),
                        with: .color(color.mix(with: .brandCoral, by: bar.warmth).opacity(bar.opacity)))
                }
            }
        }
        .frame(width: Double(BarField.count) * (Self.barWidth + Self.gap) - Self.gap, height: Self.height)
        .accessibilityHidden(true)
    }
}

/// Eases every bar towards its target, which makes each change of motion a smooth morph.
@MainActor
final class BarField {
    struct State { var top = 0.5, bottom = 0.5, warmth = 0.0, opacity = 0.0 }

    static let count = 13
    private static let center = count / 2

    private var bars = Array(repeating: State(), count: count)
    private var last: TimeInterval?

    func step(to now: TimeInterval, motion: VoiceBars.Motion, calm: Bool) -> [State] {
        let elapsed = min(0.1, now - (last ?? now - 1.0 / 60))
        last = now
        let easing = switch motion {
        case .voice: 0.03
        case .working: 0.08
        case .done: 0.07
        }
        let share = 1 - exp(-elapsed / easing)
        for index in bars.indices {
            let goal = target(index, at: now, motion: motion, calm: calm)
            bars[index].top += (goal.top - bars[index].top) * share
            bars[index].bottom += (goal.bottom - bars[index].bottom) * share
            bars[index].warmth += (goal.warmth - bars[index].warmth) * share
            bars[index].opacity += (goal.opacity - bars[index].opacity) * share
        }
        return bars
    }

    private func target(_ index: Int, at now: TimeInterval, motion: VoiceBars.Motion, calm: Bool) -> State {
        let distance = Double(abs(index - Self.center))
        switch motion {
        case .voice(let meter):
            // Outer bars show slightly older sound, so the voice travels outwards from the middle.
            let level = meter.level(at: now - distance * (calm ? 0 : 0.028))
            let breath = calm ? 0 : 0.03 * sin(now * 3.2 - distance * 0.7)
            // A fixed unevenness keeps the shape from looking like a perfect arch.
            let texture = [1, 0.74, 0.92, 0.62, 0.8, 0.5, 0.42][Int(distance)]
            let height = min(1, 0.16 + breath + level * texture)
            return State(top: 0.5 - height / 2, bottom: 0.5 + height / 2,
                         warmth: max(0, 1 - distance / 4), opacity: 1)
        case .working:
            let sweep = calm ? 0.4 : exp(-pow(Double(index) - (now * 1.1).truncatingRemainder(dividingBy: 1) * 18 + 3, 2) / 4)
            let height = 0.15 + 0.38 * sweep
            return State(top: 0.5 - height / 2, bottom: 0.5 + height / 2, warmth: sweep, opacity: 0.55 + 0.45 * sweep)
        case .done:
            let position = index - (Self.center - 2)
            guard Mark.letter.indices.contains(position) else { return State() }
            let bar = Mark.letter[position]
            return State(top: bar.top, bottom: bar.bottom, warmth: position == 2 ? 1 : 0, opacity: 1)
        }
    }
}
