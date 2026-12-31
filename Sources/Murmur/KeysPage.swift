import MurmurCore
import SwiftUI

/// The one place for every provider's API key. Other places only show the state of a key and lead here.
struct KeysPage: View {
    /// Called when a key was added, replaced or removed.
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "API Keys", detail: "Your own keys for the AI services. Each company bills you for what you use.") {}
            ForEach(Provider.allCases, id: \.self) { provider in
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name).font(.headline)
                        Text(use(of: provider)).font(.caption).foregroundStyle(.secondary)
                    }
                    KeyEditor(provider: provider, changed: changed)
                }
                .padding(16)
                .modifier(Card())
            }
            Text("Keys are stored only in your Mac's login keychain. Without a key, Murmur still works with Apple's speech recognition, but doesn't clean up or rewrite text.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func use(of provider: Provider) -> String {
        let models = TextModel.allCases.filter { $0.provider == provider }.map(\.name).formatted(.list(type: .and))
        let text = "Cleanup and transforms with \(models)"
        return provider == .openAI ? "\(text), and OpenAI's speech recognition" : text
    }
}

/// Shows whether there's a key for a provider, and leads to the API Keys page.
struct KeyStatus: View {
    let provider: Provider
    /// Set to true to point out a missing key. Goes back to false once that's done.
    @Binding var nudge: Bool
    let openKeys: () -> Void
    /// True until checked, so the button doesn't flash coral.
    @State private var hasKey = true
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            KeyLabel(provider: provider, hasKey: hasKey)
            Spacer()
            Group {
                if hasKey {
                    Button("API Keys…", action: openKeys)
                } else {
                    Button("Add Key…", action: openKeys).buttonStyle(CoralButton())
                }
            }
            .controlSize(.small)
            // Small and short, so it says "over here" rather than "wrong".
            .keyframeAnimator(initialValue: 0.0, trigger: shakes) { $0.offset(x: $1) } keyframes: { _ in
                CubicKeyframe(4, duration: 0.07)
                CubicKeyframe(-4, duration: 0.09)
                CubicKeyframe(3, duration: 0.09)
                CubicKeyframe(-2, duration: 0.08)
                CubicKeyframe(0, duration: 0.07)
            }
        }
        .modifier(KeyWatch(provider: provider, hasKey: $hasKey))
        .onChange(of: nudge, initial: true) {
            guard nudge else { return }
            nudge = false
            hasKey = Keychain.hasKey(for: provider)
            guard !hasKey, !reduceMotion else { return }
            Task {
                // Let the row or the panel appear first.
                try? await Task.sleep(for: .milliseconds(300))
                if !hasKey { shakes += 1 }
            }
        }
    }
}

/// Stays coral in a window that isn't in front, where macOS turns its own prominent buttons grey.
private struct CoralButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.brandInk)
            .padding(.horizontal, 10)
            .frame(height: 20)
            .background(Color.brandCoral.opacity(configuration.isPressed ? 0.75 : 1), in: .rect(cornerRadius: 5))
    }
}

/// Adds, replaces or removes a provider's key.
struct KeyEditor: View {
    let provider: Provider
    let changed: () -> Void
    @State private var hasKey = false
    @State private var isEditing = false
    @State private var isRemoving = false
    @State private var key = ""
    @State private var problem: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isEditing { editor } else { status }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(KeyWatch(provider: provider, hasKey: $hasKey))
        .confirmationDialog("Remove your \(provider.name) API key?", isPresented: $isRemoving) {
            Button("Remove", role: .destructive) { store("") }
        } message: {
            Text("Murmur stops using \(provider.name) until you add a key again. The key itself stays valid in your \(provider.name) account.")
        }
    }

    private var status: some View {
        HStack {
            KeyLabel(provider: provider, hasKey: hasKey)
            Spacer()
            if hasKey { Button("Remove…", role: .destructive) { isRemoving = true } }
            Button(hasKey ? "Replace…" : "Add Key…") {
                problem = nil
                isEditing = true
                isFocused = true
            }
        }
        .controlSize(.small)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            KeyField(prompt: "Paste your \(provider.name) key (\(provider.keyHint))", key: $key, isFocused: $isFocused, save: save)
            HStack {
                Link("Get a key", destination: provider.keysPage)
                    .font(.caption)
                Spacer()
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

    /// An empty value removes the key.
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

/// Hides the key until the eye is clicked, and again each time the field is opened.
private struct KeyField: View {
    let prompt: String
    @Binding var key: String
    var isFocused: FocusState<Bool>.Binding
    let save: () -> Void
    @State var isShown = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if isShown {
                    // Wraps, so that the whole key can be checked.
                    TextField(prompt, text: $key, axis: .vertical).lineLimit(1...4).autocorrectionDisabled()
                } else {
                    SecureField(prompt, text: $key)
                }
            }
            .textFieldStyle(.roundedBorder)
            .focused(isFocused)
            .onSubmit(save)
            Button(isShown ? "Hide key" : "Show key", systemImage: isShown ? "eye.slash" : "eye") {
                isShown.toggle()
                // The other field has to be there before it can take the cursor.
                Task { isFocused.wrappedValue = true }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(width: 20)
            .help(isShown ? "Hide key" : "Show key")
        }
    }
}

private struct KeyLabel: View {
    let provider: Provider
    let hasKey: Bool

    var body: some View {
        Label(hasKey ? "\(provider.name) API key in your Keychain" : "No \(provider.name) API key yet",
              systemImage: hasKey ? "key.fill" : "key.slash")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

/// Keeps up with a key that's changed in another window.
private struct KeyWatch: ViewModifier {
    let provider: Provider
    @Binding var hasKey: Bool

    func body(content: Content) -> some View {
        content.task(id: provider) {
            while !Task.isCancelled {
                hasKey = Keychain.hasKey(for: provider)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
