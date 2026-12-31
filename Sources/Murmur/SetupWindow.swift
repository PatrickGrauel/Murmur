import AppKit
import MurmurCore
import SwiftUI

/// Walks through everything Murmur needs, one step at a time, up to a first dictation.
@MainActor
final class SetupWindow: NSObject, NSWindowDelegate {
    @MainActor @Observable
    final class Navigation {
        var step = SetupStep.microphone
        /// Shows only the things to try, opened from the settings.
        var isTour = false
    }

    /// Called when the setup is closed at the last step, but not when it's closed early.
    var onFinish: (() -> Void)?

    private let settings: Settings
    private let dictation: DictationController
    private let navigation = Navigation()
    private let window: NSWindow

    init(settings: Settings, dictation: DictationController) {
        self.settings = settings
        self.dictation = dictation
        window = NSWindow(contentRect: CGRect(origin: .zero, size: SetupView.size),
                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: true)
        super.init()
        window.title = "Set Up Murmur"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.delegate = self
        followTheme()
    }

    /// Whether a dictation should land in the setup's own practice field.
    var takesDictation: Bool { window.isKeyWindow && navigation.step == .tryIt }

    func open() {
        if !window.isVisible, !window.isMiniaturized {
            navigation.isTour = false
            navigation.step = settings.setup == .finished ? .microphone : .resuming(
                microphone: Permissions.microphone, accessibility: Permissions.accessibility,
                fnIsFree: !Permissions.fnHasSystemAction)
            fill()
        }
        if settings.setup == nil { settings.setup = .started }
        show()
    }

    /// Shows the things to try without the rest of the setup. A setup that's still open comes first.
    func openTour() {
        if !window.isVisible, !window.isMiniaturized {
            navigation.isTour = true
            navigation.step = .explore
            fill()
        }
        show()
    }

    private func fill() {
        let host = NSHostingController(rootView: SetupView(
            settings: settings, dictation: dictation, navigation: navigation,
            comeBack: { [weak self] in self?.show() }, finish: { [weak self] in self?.window.close() }))
        // Otherwise the height of the title bar is added on top.
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(SetupView.size)
        window.center()
    }

    /// Stops watching the permissions, so a closed setup doesn't come back by itself.
    func windowWillClose(_ notification: Notification) {
        window.contentViewController = nil
        // The last step only informs, so closing the window there counts as done, too.
        guard navigation.step == .explore, !navigation.isTour else { return }
        settings.setup = .finished
        onFinish?()
    }

    private func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Also gets in front of System Settings when macOS doesn't let Murmur become the active app.
        window.orderFrontRegardless()
    }

    private func followTheme() {
        withObservationTracking {
            window.appearance = settings.theme.appearance
            window.isOpaque = settings.theme != .glass
            window.backgroundColor = settings.theme == .glass ? .clear : .windowBackgroundColor
        } onChange: { [weak self] in
            Task { @MainActor in self?.followTheme() }
        }
    }
}

private struct SetupView: View {
    static let size = CGSize(width: 560, height: 500)

    let settings: Settings
    let dictation: DictationController
    @Bindable var navigation: SetupWindow.Navigation
    /// Brings the window back after a trip to System Settings.
    let comeBack: () -> Void
    let finish: () -> Void

    @State private var microphone = Permissions.microphone
    @State private var accessibility = Permissions.accessibility
    @State private var fnIsFree = !Permissions.fnHasSystemAction
    @State private var hasDictated = false

    private var step: SetupStep { navigation.step }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 26, weight: .semibold, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                content
            }
            .padding(.top, 30)
            Spacer(minLength: 16)
            footer
        }
        .padding(.horizontal, 36)
        .padding(.top, 44)
        .padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background { ThemeBackground(theme: settings.theme) }
        .ignoresSafeArea()
        .task {
            // These are changed in System Settings, which doesn't notify other apps.
            while !Task.isCancelled {
                microphone = Permissions.microphone
                accessibility = Permissions.accessibility
                fnIsFree = !Permissions.fnHasSystemAction
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: microphone) { if microphone, step == .microphone { comeBack() } }
        .onChange(of: accessibility) { if accessibility, step == .accessibility { comeBack() } }
        .onChange(of: fnIsFree) { if fnIsFree, step == .fnKey { comeBack() } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            MarkView(height: 22)
            Text("Murmur").font(.system(size: 15, weight: .semibold, design: .rounded))
            Spacer()
            if !navigation.isTour {
                HStack(spacing: 6) {
                    ForEach(SetupStep.allCases, id: \.self) { item in
                        Capsule()
                            .fill(item == step ? Color.brandCoral : .primary.opacity(item.rawValue < step.rawValue ? 0.4 : 0.14))
                            .frame(width: item == step ? 20 : 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(step.rawValue + 1) of \(SetupStep.allCases.count)")
            }
        }
    }

    private var title: String {
        switch step {
        case .microphone: "Let Murmur hear you"
        case .accessibility: "Let Murmur type for you"
        case .fnKey: "Free up the fn key"
        case .language: "Choose your language"
        case .tryIt: hasDictated ? "That's all there is to it" : "Try it out"
        case .polish: "Clean up what you say"
        case .explore: "Things to try"
        }
    }

    private var detail: String {
        switch step {
        case .microphone:
            "Murmur turns your voice into text in any app. It listens only while you record, and your voice stays on this Mac unless you choose OpenAI's speech recognition later."
        case .accessibility:
            "macOS calls this Accessibility. Murmur uses it to notice the fn key and to put the text where your cursor is."
        case .fnKey:
            "You hold fn to talk. By default, macOS also does something else with that key, like opening the emoji picker."
        case .language:
            "Speech is turned into text on this Mac. The first time, macOS may need to download a speech model."
        case .tryIt:
            hasDictated ? "In other apps, the text appears where your cursor is, so click into a text field first."
                : "The text will appear in the box below."
        case .polish:
            "Optional. AI can remove the ums and fix the punctuation. The text of your dictations and the name of the app you're typing in are then sent to \(settings.model.provider.name)."
        case .explore:
            "Murmur can do more than type what you say."
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .microphone:
            RequirementCard(symbol: "mic.fill", name: "Microphone", isDone: microphone, done: "Allowed",
                            todo: "Not allowed yet", button: "Allow…", action: Permissions.askForMicrophone)
        case .accessibility:
            RequirementCard(symbol: "accessibility", name: "Accessibility", isDone: accessibility, done: "Allowed",
                            todo: "Turn on Murmur in the list", button: "Allow…", action: Permissions.askForAccessibility)
        case .fnKey:
            RequirementCard(symbol: "globe", name: "Press 🌐 key to", isDone: fnIsFree, done: "Set to “Do Nothing”",
                            todo: "Set this to “Do Nothing”", button: "Open Keyboard Settings…",
                            action: Permissions.openKeyboardSettings)
        case .language: LanguageStep(settings: settings)
        case .tryIt: TryStep(settings: settings, dictation: dictation, hasDictated: $hasDictated)
        case .explore: ExploreStep(settings: settings, isTour: navigation.isTour)
        case .polish:
            VStack(alignment: .leading, spacing: 12) {
                PolishSection(settings: settings, changed: dictation.forgetProblems)
                    .padding(16)
                    .modifier(Card())
                Text("**From experience, this costs half a cent to 3 cents a day. Even 100 dictations, which is a lot for one day, cost only 2 to 3 cents.** You need your own API key, and \(settings.model.provider.name) bills you directly. You can add or change keys later under API Keys.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footer: some View {
        HStack {
            if let previous = step.previous, !navigation.isTour { Button("Back") { navigation.step = previous } }
            Spacer()
            Button(continueTitle, action: advance)
                .buttonStyle(.borderedProminent)
                .tint(.selection)
                // Return belongs to the text field while there is one.
                .keyboardShortcut(step == .tryIt || step == .polish ? nil : .defaultAction)
                .disabled(isBlocked)
        }
        .controlSize(.large)
    }

    /// Nothing works without the two permissions. Everything else can be skipped.
    private var isBlocked: Bool {
        switch step {
        case .microphone: !microphone
        case .accessibility: !accessibility
        default: false
        }
    }

    private var continueTitle: String {
        switch step {
        case .fnKey where !fnIsFree, .tryIt where !hasDictated: "Skip"
        case .explore: navigation.isTour ? "Done" : "Finish"
        default: "Continue"
        }
    }

    private func advance() {
        // Waits until the language is chosen, so the wrong model isn't downloaded.
        if step == .language { dictation.prepareLanguage() }
        if let next = step.next { navigation.step = next } else { finish() }
    }
}

/// Something that has to be changed in System Settings, and whether it has been.
private struct RequirementCard: View {
    let symbol: String, name: String
    let isDone: Bool
    let done: String, todo: String, button: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 20)).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(isDone ? done : todo).font(.callout).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if isDone {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green).accessibilityHidden(true)
            } else {
                Button(button, action: action)
            }
        }
        .padding(16)
        .frame(minHeight: 68)
        .modifier(Card())
    }
}

private struct LanguageStep: View {
    let settings: Settings
    @State private var supported: [Language] = []

    private var isFull: Bool { settings.languages.count >= Transcriber.maximumLanguages }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                ForEach(settings.languages, id: \.self) { language in
                    row(language)
                    if language != settings.languages.last { Divider().padding(.leading, 16) }
                }
            }
            .modifier(Card())
            HStack {
                Menu("Another Language") {
                    ForEach(supported.filter { !settings.languages.contains($0) }, id: \.self) { language in
                        Button(language.fullName) { settings.add(language) }
                    }
                }
                .fixedSize()
                .disabled(isFull)
                Spacer()
                Text("You can switch any time in the menu bar.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { supported = await Transcriber.supportedLanguages() }
    }

    private func row(_ language: Language) -> some View {
        let isSelected = settings.language == language
        return Button { settings.language = language } label: {
            HStack {
                Text(language.fullName)
                Spacer()
                if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brandCoral) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// What Murmur can do beyond plain dictation, with the user's own shortcuts.
struct ExploreStep: View {
    let settings: Settings
    let isTour: Bool
    @State private var hasKey = true

    private var rewrite: Transform? { settings.transformsOn ? settings.transforms.first { $0.digit != nil } : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("globe", "Translate as you speak", needsAI: true) {
                Text("“Translate into Spanish: I'd like to buy a cake today” types **Me gustaría comprar un pastel hoy.**")
            }
            row("arrow.uturn.backward", "Change your mind", needsAI: true) {
                Text("“Let's meet Thursday, no wait, Friday” types **Let's meet Friday.**")
            }
            if let rewrite, let digit = rewrite.digit {
                row("wand.and.sparkles", "Improve what's already written", needsAI: true) {
                    Text("Select text in any app and press **⌥ \(digit)** for “\(rewrite.name)”.")
                }
            }
            if let capture = settings.captureShortcuts[.text] {
                row("text.viewfinder", "Copy text you can't select", needsAI: false) {
                    Text("Press **\(capture.label)** and drag over a video or picture. Then paste.")
                }
            }
            Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
        }
        .onAppear { hasKey = Keychain.hasKey(for: settings.model.provider) }
    }

    private var note: String {
        if !hasKey {
            return isTour ? "Those marked AI need an API key. Add one under API Keys."
                : "Those marked AI need an API key. Go back to add one, or do it later."
        }
        if !settings.polish { return "Translating and changing your mind need Polish with AI, which is turned off." }
        return isTour ? "Names that come out wrong? Add them under Dictionary."
            : "Names that come out wrong? Add them under Dictionary. You can see this page again from Settings."
    }

    private func row(_ symbol: String, _ title: String, needsAI: Bool, @ViewBuilder detail: () -> Text) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Color.brandCoral).frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.callout.weight(.semibold))
                    if needsAI {
                        Text("AI").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.primary.opacity(0.09), in: .capsule)
                            .accessibilityLabel("Uses AI")
                    }
                }
                detail().font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .modifier(Card())
        .accessibilityElement(children: .combine)
    }
}

private struct TryStep: View {
    let settings: Settings
    let dictation: DictationController
    @Binding var hasDictated: Bool
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text("Hold")
                KeyCap("fn")
                Text("and say “This is my first dictation”, then let go.")
            }
            .accessibilityElement(children: .combine)
            TextEditor(text: $text)
                .font(.system(size: 15))
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .padding(12)
                .frame(height: 104)
                .modifier(Card(isSelected: dictation.state == .recording))
                .accessibilityLabel("Practice field")
            status.font(.callout).frame(minHeight: 34, alignment: .top)
        }
        .onAppear { isFocused = true }
        .onChange(of: dictation.state) { _, state in
            // The text is pasted wherever the cursor is, so make sure it's here.
            if state == .recording { isFocused = true }
        }
        // Only a dictation that arrived counts, not typing.
        .onChange(of: text) { if let last = dictation.lastDictation, text.contains(last) { hasDictated = true } }
    }

    @ViewBuilder private var status: some View {
        if let downloading = dictation.downloading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Downloading \(downloading.name). You can already speak, but the text will take longer.")
            }
            .foregroundStyle(.secondary)
        } else if dictation.state == .recording {
            Text("Listening for \(settings.language.name)…").foregroundStyle(.secondary)
        } else if dictation.state == .working {
            Text("Writing it up…").foregroundStyle(.secondary)
        } else if let notice = dictation.notice {
            Label(notice, systemImage: "exclamationmark.circle.fill").fixedSize(horizontal: false, vertical: true)
        } else if hasDictated {
            Text("For longer texts, tap fn twice to record hands-free, and press it again to stop.").foregroundStyle(.secondary)
        } else {
            Text("Nothing happening? Quit other dictation apps that use fn, then try again.").foregroundStyle(.secondary)
        }
    }
}
