import MurmurCore
import SwiftUI

struct SettingsPage: View {
    @Bindable var settings: Settings
    let forgetProblems: () -> Void
    let openKeys: () -> Void
    let openSetup: () -> Void
    let openTour: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Settings", detail: "How Murmur looks and listens, and capturing from the screen.") {}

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

            SpeechCard(settings: settings, changed: forgetProblems, openKeys: openKeys)

            CaptureCard(settings: settings)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Things to try").font(.headline)
                    Text("Translating, rewriting and more, with examples").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Show…", action: openTour).accessibilityLabel("Show things to try")
            }
            .padding(16)
            .modifier(Card())

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Setup").font(.headline)
                    Text("Go through the permissions, the fn key and a test dictation again")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Setup…", action: openSetup)
            }
            .padding(16)
            .modifier(Card())
        }
    }
}

/// OpenAI's price and what it gets are shown before it's chosen, not only after.
private struct SpeechCard: View {
    @Bindable var settings: Settings
    let changed: () -> Void
    let openKeys: () -> Void
    @State private var keyNudge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speech recognition").font(.headline)
                    Text("What turns your voice into text").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Speech recognition", selection: $settings.speech) {
                    ForEach(SpeechEngine.allCases, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented).tint(.selection)
                .labelsHidden()
                .fixedSize()
            }
            DataFlow(settings: settings).padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 5) {
                Text("**Apple:** perfectly fine for everyday language. Free, works offline, and your voice stays on this Mac.")
                Text("**OpenAI:** highly recommended for anything more complex, especially jargon, technical terms or mixed languages, where it clearly outperformed Apple in our test. Uses the transcription model gpt-transcribe, which costs \(price) per hour of speech, usually far more than cleaning up the text. Your recordings, your languages and your dictionary words are sent to OpenAI. If it can't be reached, Apple's is used.")
            }
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if settings.speech == .openAI { KeyStatus(provider: .openAI, nudge: $keyNudge, openKeys: openKeys) }
        }
        .padding(16)
        .modifier(Card())
        .onChange(of: settings.speech) {
            changed()
            keyNudge = settings.speech == .openAI
        }
    }

    private var price: String {
        (OpenAITranscriber.pricePerMinute * 60).formatted(.currency(code: "USD").precision(.fractionLength(2)))
    }
}

private struct CaptureCard: View {
    @Bindable var settings: Settings
    @State private var isAllowed = Permissions.screenRecording

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Screen capture").font(.headline)
                Text("Press the shortcut, then drag over part of the screen. The result goes to the clipboard.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(CaptureKind.allCases, id: \.self) { ShortcutRow(settings: settings, kind: $0) }
            Text("Murmur keeps these keys from other apps. With Left ⌘ S, use the right ⌘ key to save.")
                .font(.caption).foregroundStyle(.secondary)
            if !isAllowed {
                HStack {
                    Text("Needs Screen Recording permission").font(.caption)
                    Spacer()
                    Button("Allow…") {
                        Permissions.requestScreenRecording()
                        Permissions.openSettings("Privacy_ScreenCapture")
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(16)
        .modifier(Card())
        .task {
            // Changed in System Settings, which doesn't notify other apps.
            while !Task.isCancelled {
                isAllowed = Permissions.screenRecording
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// Shows a capture's shortcut. Click it and press other keys to change it.
private struct ShortcutRow: View {
    let settings: Settings
    let kind: CaptureKind
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack {
                Text(kind.title)
                Spacer()
                Button(monitor == nil ? settings.captureShortcuts[kind]?.label ?? "Off" : "Press keys…") {
                    if monitor == nil { listen() } else { stop() }
                }
                .help("Click, then press the new shortcut. Escape cancels.")
                .accessibilityLabel("Shortcut for \(kind.title)")
                .accessibilityValue(settings.captureShortcuts[kind]?.label ?? "Off")
                if settings.captureShortcuts[kind] != nil {
                    Button("Turn off", systemImage: "xmark.circle.fill") {
                        stop()
                        settings.captureShortcuts[kind] = nil
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Turn off this shortcut")
                }
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func listen() {
        // Only one row can listen at a time.
        guard !settings.isChoosingShortcut else { return }
        problem = nil
        settings.isChoosingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { choose(event) }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        problem = nil
        settings.isChoosingShortcut = false
    }

    private func choose(_ event: NSEvent) {
        if event.keyCode == 53 { return stop() } // Escape
        guard let shortcut = KeyShortcut(
            keyCode: event.keyCode, eventFlags: UInt64(event.modifierFlags.rawValue),
            characters: event.charactersIgnoringModifiers)
        else {
            problem = "Hold ⌘, ⌃ or ⌥ and press a letter, digit or symbol."
            return
        }
        if let other = settings.captureShortcuts.first(where: { $0.key != kind && $0.value.isSameKeys(as: shortcut) }) {
            problem = "\(shortcut.label) is already used for “\(other.key.title)”."
            return
        }
        if settings.usesForTransforms(shortcut) {
            problem = "\(shortcut.label) is already used on the Transforms page."
            return
        }
        settings.captureShortcuts[kind] = shortcut
        stop()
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
