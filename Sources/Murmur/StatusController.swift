import AppKit
import MurmurCore
import SwiftUI

/// The menu bar icon and the panel it opens.
@MainActor
final class StatusController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let dictation: DictationController
    private var waving: Task<Void, Never>?

    init(settings: Settings, dictation: DictationController, openWindow: @escaping (MainView.Page) -> Void,
         openSetup: @escaping () -> Void) {
        self.dictation = dictation
        super.init()
        let popover = popover
        let host = NSHostingController(rootView: PanelView(settings: settings, dictation: dictation, openWindow: { page in
            popover.performClose(nil)
            openWindow(page)
        }, openSetup: {
            popover.performClose(nil)
            openSetup()
        }))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.hasFullSizeContent = true
        item.button?.target = self
        item.button?.action = #selector(toggle)
        show(.idle)
        followTheme(of: settings)
    }

    private func followTheme(of settings: Settings) {
        withObservationTracking { popover.appearance = settings.theme.appearance } onChange: { [weak self] in
            Task { @MainActor in self?.followTheme(of: settings) }
        }
    }

    func show(_ state: DictationController.State) {
        // The wave starts in `wave(to:)`, once the microphone is running.
        guard state != .recording else { return }
        waving?.cancel()
        waving = nil
        setImage(state == .working ? Mark.menuBarImage(Mark.dots, label: "Murmur: working")
                                   : Mark.menuBarImage(Mark.letter, label: "Murmur: idle"))
    }

    /// Turns the logo gold and lets it move with the voice until the state changes.
    func wave(to meter: LevelMeter) {
        waving?.cancel()
        waving = Task { [weak self] in
            // fn is also used with other keys, which shouldn't flash the icon.
            try? await Task.sleep(for: .milliseconds(130))
            let start = ProcessInfo.processInfo.systemUptime
            var level = 0.0
            while !Task.isCancelled, let self {
                let now = ProcessInfo.processInfo.systemUptime
                level += (meter.level(at: now) - level) * 0.4
                let wave = Mark.wave(at: now, level: level, calm: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                // Grow out of the logo instead of jumping.
                let share = min(1, (now - start) / 0.25)
                let bars = zip(Mark.letter, wave).map { $0.mixed(with: $1, by: share) }
                let isDark = item.button?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                setImage(Mark.menuBarImage(bars, color: NSColor(isDark ? .brandGold : .brandDeepGold),
                                           label: "Murmur: recording"))
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func setImage(_ image: NSImage) {
        item.button?.image = image
        if item.button?.toolTip != image.accessibilityDescription { item.button?.toolTip = image.accessibilityDescription }
    }

    @objc func toggle() {
        if popover.isShown { return close() }
        guard let button = item.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        dictation.panelWillOpen()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// A panel opened while the app is launching or a window is closing goes away again at once, so this waits a moment.
    func openSoon() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !popover.isShown { toggle() }
        }
    }

    func close() { popover.performClose(nil) }
}
