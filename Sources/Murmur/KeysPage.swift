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
    let openKeys: () -> Void
    @State private var hasKey = false

    var body: some View {
        HStack {
            KeyLabel(provider: provider, hasKey: hasKey)
            Spacer()
            Button(hasKey ? "API Keys…" : "Add Key…", action: openKeys).controlSize(.small)
        }
        .modifier(KeyWatch(provider: provider, hasKey: $hasKey))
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
            SecureField("Paste your \(provider.name) key (\(provider.keyHint))", text: $key)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(save)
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
        content.task {
            while !Task.isCancelled {
                hasKey = Keychain.hasKey(for: provider)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
