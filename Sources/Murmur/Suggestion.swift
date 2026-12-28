import AppKit
import MurmurCore
import SwiftUI

/// Asks in the menu bar panel, for as long as the question is unanswered.
struct SuggestionCard: View {
    let fix: Fix
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Add “\(fix.word)” to your dictionary?").font(.headline)
                Text("You changed “\(fix.heard)” to it.").font(.caption).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("No") { answer(false) }
            Button("Add") { answer(true) }
        }
        .controlSize(.small)
        .padding(12)
        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 10))
    }
}

struct SuggestionView: View {
    let fix: Fix
    let look: PillLook
    let answer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("Add “\(fix.word)” to your dictionary?")
                .foregroundStyle(look.foreground).lineLimit(1).truncationMode(.middle).frame(maxWidth: 360)
                .fixedSize()
            button("No", fill: look.foreground.opacity(0.14), text: look.foreground) { answer(false) }
            button("Add", fill: .brandCoral, text: .brandInk) { answer(true) }
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(height: 34)
        .modifier(PillSurface(look: look))
        // Room for the shadow.
        .padding(12)
        .environment(\.colorScheme, look == .light ? .light : .dark)
    }

    private func button(_ title: String, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).foregroundStyle(text).padding(.horizontal, 11).frame(height: 23)
                .background(fill, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

/// The question above the recording pill. It takes clicks but never keyboard focus, so typing goes on undisturbed.
@MainActor
final class SuggestionPanel {
    private let settings: Settings
    private let answer: (Fix, Bool) -> Void
    private let panel: NSPanel
    private var timeout: Task<Void, any Error>?

    init(settings: Settings, answer: @escaping (Fix, Bool) -> Void) {
        self.settings = settings
        self.answer = answer
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    /// Goes away by itself after a while. The menu bar panel keeps the question.
    func show(_ fix: Fix?) {
        timeout?.cancel()
        guard let fix, let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return panel.orderOut(nil) }
        let view = ClickThroughView(rootView: SuggestionView(fix: fix, look: settings.theme.pillLook) { [answer] in answer(fix, $0) })
        let size = view.fittingSize
        panel.contentView = view
        // Clear of the recording pill, which ends 46 points above the Dock.
        panel.setFrame(CGRect(x: area.midX - size.width / 2, y: area.minY + 46, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        timeout = Task { [panel] in
            try await Task.sleep(for: .seconds(12))
            panel.orderOut(nil)
        }
    }
}

/// Reacts to the first click even though Murmur isn't the app in front.
private final class ClickThroughView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
