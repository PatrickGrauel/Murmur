import AppKit
import MurmurCore
import SwiftUI

/// What the pill shows. Views only read this; `RecordingPill` changes it.
@MainActor @Observable
final class PillModel {
    enum Phase {
        case recording(LevelMeter, Language), working, done, message(String)
    }

    var phase = Phase.working
    /// Recording hands-free, until fn is pressed.
    var isLocked = false
    var isVisible = false
}

struct PillView: View {
    let model: PillModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer()
            if model.isVisible {
                content
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Color.brandInk.gradient, in: .capsule)
                    .overlay { Capsule().strokeBorder(.white.opacity(0.14)) }
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                    .transition(reduceMotion
                        ? .opacity : .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 14)))
            }
        }
        .padding(.bottom, 20)
        .frame(width: RecordingPill.size.width, height: RecordingPill.size.height)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var content: some View {
        if case .message(let text) = model.phase {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.brandCoral)
                Text(text).foregroundStyle(Color.brandIvory).lineLimit(1)
            }
            .font(.system(size: 12.5, weight: .medium))
        } else {
            // One view for all three motions, so the bars morph instead of being replaced.
            HStack(spacing: 10) {
                VoiceBars(motion: motion)
                if case .recording(_, let language) = model.phase {
                    Text(language.shortName)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.brandIvory.opacity(0.6))
                        .transition(.opacity)
                    if model.isLocked {
                        HStack(spacing: 5) {
                            KeyCap("fn")
                            Text("to stop").font(.system(size: 11.5)).foregroundStyle(Color.brandIvory.opacity(0.8))
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
    }

    private var motion: VoiceBars.Motion {
        switch model.phase {
        case .recording(let meter, _): .voice(meter)
        case .working: .working
        case .done, .message: .done
        }
    }
}

/// The floating pill at the bottom of the screen. It never takes focus or clicks.
@MainActor
final class RecordingPill {
    static let size = CGSize(width: 460, height: 100)

    let model = PillModel()
    private let settings: Settings
    private let panel: NSPanel
    private var recordingPhase: PillModel.Phase?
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
            model.isLocked = false
            recordingPhase = .recording(meter, language)
            change = Task {
                try await Task.sleep(for: .milliseconds(130))
                present(.recording(meter, language))
            }
        case .locked:
            // May arrive before the delayed pill above, whose change was just cancelled.
            if let recordingPhase { present(recordingPhase, isLocked: true) }
        case .working: present(.working)
        case .done:
            present(.done)
            hide(after: .milliseconds(750))
        case .cancelled: hide(after: .zero)
        case .message(let text):
            present(.message(text))
            hide(after: .seconds(3))
        }
    }

    private func present(_ phase: PillModel.Phase, isLocked: Bool = false) {
        if !panel.isVisible {
            // The screen that has keyboard focus, just above the Dock.
            guard let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
            panel.setFrameOrigin(CGPoint(x: area.midX - Self.size.width / 2, y: area.minY))
            panel.orderFrontRegardless()
        }
        withAnimation(.spring(duration: 0.32, bounce: 0.28)) {
            model.phase = phase
            model.isLocked = isLocked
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
