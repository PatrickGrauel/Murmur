import AppKit
import MurmurCore
import SwiftUI

enum PillLook {
    case glass, black, light

    /// For text and bars.
    var foreground: Color { self == .light ? .brandInk : .white }
}

/// What the pill shows. Views only read this; `RecordingPill` changes it.
@MainActor @Observable
final class PillModel {
    enum Phase {
        case recording(LevelMeter, Language), working, done, copied(String), message(String)
    }

    var phase = Phase.working
    var isVisible = false
    var look = PillLook.glass
}

struct PillView: View {
    let model: PillModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer()
            if model.isVisible {
                content
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .modifier(PillSurface(look: model.look))
                    .transition(reduceMotion
                        ? .opacity : .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 14)))
            }
        }
        .padding(.bottom, 20)
        .frame(width: RecordingPill.size.width, height: RecordingPill.size.height)
        .environment(\.colorScheme, model.look == .light ? .light : .dark)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .message(let text): label(text, symbol: "exclamationmark.circle.fill")
        case .copied(let text): label(text, symbol: "checkmark.circle.fill")
        case .recording, .working, .done:
            // One view for all three motions, so the bars morph instead of being replaced.
            HStack(spacing: 7) {
                VoiceBars(motion: motion, color: model.look.foreground)
                if case .recording(_, let language) = model.phase {
                    Text(language.shortName)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(model.look.foreground.opacity(0.85))
                        .transition(.opacity)
                }
            }
        }
    }

    private func label(_ text: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(Color.brandCoral)
            Text(text).foregroundStyle(model.look.foreground).lineLimit(1)
        }
        .font(.system(size: 11.5, weight: .medium))
    }

    private var motion: VoiceBars.Motion {
        switch model.phase {
        case .recording(let meter, _): .voice(meter)
        case .working: .working
        case .done, .copied, .message: .done
        }
    }
}

struct PillSurface: ViewModifier {
    let look: PillLook

    func body(content: Content) -> some View {
        switch look {
        case .glass:
            // The tint keeps white text readable over a white page. The bright edge and the shadow
            // set the pill apart from a dark window, where the glass alone all but disappears.
            content
                .glassEffect(.clear.tint(.black.opacity(0.55)), in: .capsule)
                .overlay { Capsule().strokeBorder(.white.opacity(0.45)) }
                .shadow(color: .black.opacity(0.3), radius: 7, y: 3)
        case .black: solid(content, .black, border: .white.opacity(0.16))
        case .light: solid(content, .white, border: .black.opacity(0.1))
        }
    }

    private func solid(_ content: Content, _ fill: Color, border: Color) -> some View {
        content
            .background(fill, in: .capsule)
            .overlay { Capsule().strokeBorder(border) }
            .shadow(color: .black.opacity(0.25), radius: 7, y: 3)
    }
}

/// The floating pill at the bottom of the screen. It never takes focus or clicks.
@MainActor
final class RecordingPill {
    static let size = CGSize(width: 460, height: 100)

    let model = PillModel()
    private let settings: Settings
    private let panel: NSPanel
    private var change: Task<Void, any Error>?

    init(settings: Settings) {
        self.settings = settings
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: PillView(model: model))
        followLook()
    }

    /// Shows the pill for a moment when another theme is chosen.
    private func followLook() {
        withObservationTracking { model.look = settings.theme.pillLook } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.followLook()
                if self.settings.showsPill, !self.model.isVisible {
                    self.present(.done)
                    self.hide(after: .milliseconds(1500))
                }
            }
        }
    }

    func show(_ feedback: DictationController.Feedback) {
        change?.cancel()
        if !settings.showsPill {
            // Without the pill, only problems are worth showing. Anything still on screen goes away.
            guard case .message = feedback else { return hide(after: .zero) }
        }
        switch feedback {
        case .recording(let meter, let language):
            // fn is also used with other keys, like the arrows, which shouldn't flash the pill.
            change = Task {
                try await Task.sleep(for: .milliseconds(130))
                present(.recording(meter, language))
            }
        case .working: present(.working)
        case .done:
            present(.done)
            hide(after: .milliseconds(750))
        case .cancelled: hide(after: .zero)
        case .copied(let text):
            present(.copied(text))
            hide(after: .milliseconds(1500))
        case .message(let text):
            present(.message(text))
            hide(after: .seconds(3))
        }
    }

    private func present(_ phase: PillModel.Phase) {
        if !panel.isVisible {
            // The screen that has keyboard focus, just above the Dock.
            guard let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
            panel.setFrameOrigin(CGPoint(x: area.midX - Self.size.width / 2, y: area.minY))
            panel.orderFrontRegardless()
        }
        withAnimation(.spring(duration: 0.32, bounce: 0.28)) {
            // Looked up every time, because Auto follows the Mac's light or dark mode.
            model.look = settings.theme.pillLook
            model.phase = phase
            model.isVisible = true
        }
    }

    private func hide(after delay: Duration) {
        change = Task {
            try await Task.sleep(for: delay)
            withAnimation(.easeIn(duration: 0.18)) { model.isVisible = false }
            try await Task.sleep(for: .milliseconds(250))
            // Taking the panel away also stops the animation, so an idle Murmur uses no CPU.
            panel.orderOut(nil)
        }
    }
}
