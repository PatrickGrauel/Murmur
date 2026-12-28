import MurmurCore
import SwiftUI

/// The panel that opens from the menu bar.
struct PanelView: View {
    @Bindable var settings: Settings
    let dictation: DictationController
    let openWindow: (MainView.Page) -> Void
    let openSetup: () -> Void

    @State private var microphone = Permissions.microphone
    @State private var accessibility = Permissions.accessibility
    @State private var fnHasSystemAction = Permissions.fnHasSystemAction

    var body: some View {
        VStack(spacing: 0) {
            Hero(dictation: dictation, ready: microphone && accessibility)
            VStack(alignment: .leading, spacing: 14) {
                if let problem = dictation.apiProblem {
                    APIProblemCard(remedy: problem, meanwhile: "Until then, your words are pasted without cleanup.")
                }
                // One account problem can stop both services, so it's shown once.
                if let problem = dictation.speechProblem, problem != dictation.apiProblem {
                    APIProblemCard(remedy: problem, meanwhile: "Until then, Apple's speech recognition is used. The key is under Settings.")
                }
                if let fix = dictation.suggestions.first { SuggestionCard(fix: fix) { dictation.answer(fix, add: $0) } }
                if let notice = dictation.notice {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.brandCoral)
                        Text(notice).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
                if settings.setup == .started {
                    setupHint
                    Divider()
                } else {
                    if !(microphone && accessibility) {
                        permissions
                        Divider()
                    }
                    if fnHasSystemAction {
                        fnHint
                        Divider()
                    }
                }
                language
                Divider()
                PolishSection(settings: settings, changed: dictation.forgetProblems)
                Divider()
                VStack(spacing: 2) {
                    PageButton(page: .style, detail: "A tone for each kind of app", open: openWindow)
                    PageButton(page: .dictionary, detail: "Names and words to get right", open: openWindow)
                    PageButton(page: .transforms, detail: "Rewrite selected text with ⌥1, ⌥2, ⌥3", open: openWindow)
                    PageButton(page: .usage, detail: usageSummary, open: openWindow)
                    PageButton(page: .settings, detail: "Theme, speech and screen capture", open: openWindow)
                }
                .padding(.horizontal, -8)
                if let text = dictation.lastDictation {
                    Divider()
                    LastDictation(text: text)
                }
                Divider()
                footer
            }
            .padding(16)
        }
        .frame(width: 320)
        // Continues into the popover's arrow.
        .background { ThemeBackground(theme: settings.theme).ignoresSafeArea() }
        .task {
            // Permissions are changed in System Settings, which doesn't notify other apps.
            while !Task.isCancelled {
                microphone = Permissions.microphone
                accessibility = Permissions.accessibility
                fnHasSystemAction = Permissions.fnHasSystemAction
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var language: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("I'm speaking").font(.headline)
                Spacer()
                if let downloading = dictation.downloading {
                    ProgressView().controlSize(.mini)
                    Text("Downloading \(downloading.name)").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                languagePicker
                Button("Languages", systemImage: "plus") { openWindow(.languages) }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .help("Add or remove languages")
            }
            .controlSize(.large)
            .onChange(of: settings.language) { dictation.prepareLanguage() }
        }
    }

    @ViewBuilder private var languagePicker: some View {
        let picker = Picker("Language", selection: $settings.language) {
            ForEach(settings.languages, id: \.self) { Text(settings.label(for: $0)) }
        }
        .labelsHidden()
        .buttonSizing(.flexible)
        // More than three don't fit side by side.
        if settings.languages.count > 3 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented).tint(.selection) }
    }

    /// The setup covers the permissions and the fn key, so this replaces both.
    private var setupHint: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Setup isn't finished").font(.headline)
                Text("Pick up where you left off.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Continue…", action: openSetup)
        }
    }

    private var fnHint: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("macOS uses fn too").font(.headline)
                Text("In Keyboard settings, set “Press 🌐 key to” to “Do Nothing”.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Open…") { Permissions.openKeyboardSettings() }
        }
    }

    private var usageSummary: String {
        let month = settings.usage.totals(.month)
        return "\(month.words.formatted()) words this month, \(month.cost.dollars)"
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 10) {
            PermissionRow(name: "Microphone", reason: "Hears you while you record",
                          granted: microphone, pane: "Privacy_Microphone")
            PermissionRow(name: "Accessibility", reason: "Notices the key, pastes the text",
                          granted: accessibility, pane: "Privacy_Accessibility")
        }
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .help("Quit Murmur (⌘Q)")
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// The branded top: the mark, and what to do right now.
private struct Hero: View {
    let dictation: DictationController
    let ready: Bool

    var body: some View {
        HStack(spacing: 16) {
            MarkView(height: 42)
            VStack(alignment: .leading, spacing: 5) {
                Text("Murmur").font(.system(size: 17, weight: .semibold, design: .rounded))
                instruction
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var instruction: some View {
        if !ready {
            Text("Needs your permission to start")
        } else {
            switch dictation.state {
            case .idle:
                HStack(spacing: 5) {
                    Text("Hold")
                    KeyCap("fn")
                    Text("to talk, or tap twice")
                }
                .accessibilityElement()
                .accessibilityLabel("Hold fn and speak, or tap it twice to record hands-free")
            case .recording: Text("Listening…")
            case .working: Text("Writing it up…")
            }
        }
    }
}

/// Opens a page of the main window.
private struct PageButton: View {
    let page: MainView.Page
    let detail: String
    let open: (MainView.Page) -> Void
    @State private var isHovered = false

    var body: some View {
        Button { open(page) } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol).font(.system(size: 14)).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(page.title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.primary.opacity(isHovered ? 0.07 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

struct PolishSection: View {
    @Bindable var settings: Settings
    /// Called when another key or service is used from now on.
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $settings.polish) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Polish with AI").font(.headline)
                        Text("Removes filler words, fixes punctuation").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            .toggleStyle(.switch)
            .tint(.brandCoral)

            if settings.polish {
                ModelPicker(settings: settings)
                KeyRow(provider: settings.model.provider, changed: changed).id(settings.model.provider)
            }
        }
        .onChange(of: settings.model.provider, changed)
    }
}

/// Shows whether there's a key for a provider, and lets the user add, change or remove it.
struct KeyRow: View {
    let provider: Provider
    let changed: () -> Void
    @State private var hasKey = false
    @State private var isEditing = false
    @State private var key = ""
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        Group { if isEditing { editor } else { status } }
            // The same key can be changed in the panel, the settings and the setup.
            .task {
                while !Task.isCancelled {
                    hasKey = Keychain.hasKey(for: provider)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private var status: some View {
        HStack {
            Label(hasKey ? "\(provider.name) API key in your Keychain" : "Needs an \(provider.name) API key",
                  systemImage: hasKey ? "key.fill" : "key.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button(hasKey ? "Change…" : "Add Key…") {
                isEditing = true
                isFocused = true
            }
            .controlSize(.small)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecureField("Paste your \(provider.name) key (\(provider.keyHint))", text: $key)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(save)
            if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
            HStack {
                Link("Get a key", destination: provider.keysPage)
                    .font(.caption)
                Spacer()
                if hasKey { Button("Remove", role: .destructive) { store("") } }
                Button("Cancel", action: close)
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .tint(.selection)
                    .disabled(trimmed.isEmpty)
            }
            .controlSize(.small)
        }
    }

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        if !trimmed.isEmpty { store(trimmed) }
    }

    private func store(_ value: String) {
        do {
            try Keychain.save(value, for: provider)
            hasKey = !value.isEmpty
            changed()
            close()
        } catch {
            problem = "Couldn't update the Keychain: \(error.localizedDescription)"
        }
    }

    private func close() {
        key = ""
        problem = nil
        isEditing = false
    }
}

private struct LastDictation: View {
    let text: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Last dictation").font(.headline)
                Spacer()
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                }
                .controlSize(.small)
            }
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: text) { copied = false }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            copied = false
        }
    }
}

/// Shown while a permission is missing.
private struct PermissionRow: View {
    let name: String, reason: String, granted: Bool, pane: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title3)
                .foregroundStyle(granted ? Color.green : Color.brandCoral)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline)
                Text(reason).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !granted { Button("Allow…") { Permissions.openSettings(pane) } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(granted ? "Allowed" : "Not allowed")
    }
}
