import MurmurCore
import SwiftUI
import UniformTypeIdentifiers

struct TransformsPage: View {
    @Bindable var settings: Settings
    @State private var editing: Transform?
    @State private var isConfirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Transforms",
                       detail: "Select text in any app and press a shortcut. Claude rewrites it in place.") {
                Toggle("Transforms", isOn: $settings.transformsOn).toggleStyle(.switch).labelsHidden().tint(.brandCoral)
            }

            Group {
                autoApply

                HStack {
                    Text("My transforms").font(.title3.weight(.semibold))
                    Spacer()
                    Button("Reset to Defaults…") { isConfirmingReset = true }
                    Button("New Transform", systemImage: "plus", action: create)
                        .buttonStyle(.borderedProminent)
                        .tint(.selection)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3), spacing: 14) {
                    ForEach(settings.transforms) { transform in
                        TransformCard(transform: transform) { editing = transform }
                    }
                }

                HStack(spacing: 6) {
                    KeyCap("⌥ O")
                    Text("shows what Claude changed last.").font(.callout).foregroundStyle(.secondary)
                }
            }
            .disabled(!settings.transformsOn)
            .opacity(settings.transformsOn ? 1 : 0.45)
        }
        .sheet(item: $editing) { TransformEditor(settings: settings, transform: $0) }
        .confirmationDialog("Reset to the three original transforms?", isPresented: $isConfirmingReset) {
            Button("Reset", role: .destructive) { settings.resetTransforms() }
        } message: {
            Text("Your own transforms and edits will be deleted.")
        }
    }

    private var autoApply: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Apply after every dictation").font(.headline)
                Text("Runs instead of polishing and styles").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Transform", selection: $settings.autoApplyID) {
                ForEach(settings.transforms) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!settings.autoApply)
            Toggle("Apply after every dictation", isOn: $settings.autoApply)
                .toggleStyle(.switch).labelsHidden().tint(.brandCoral)
                .disabled(settings.transforms.isEmpty)
        }
        .padding(16)
        .modifier(Card())
    }

    private func create() {
        editing = Transform(name: "", summary: "", prompt: "", digit: Transform.freeDigit(in: settings.transforms))
    }
}

private struct TransformCard: View {
    let transform: Transform
    let edit: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: edit) {
            VStack(alignment: .leading, spacing: 4) {
                if let digit = transform.digit {
                    KeyCap("⌥ \(digit)")
                } else {
                    Text("No shortcut").font(.caption).foregroundStyle(.tertiary).padding(.vertical, 2)
                }
                Spacer(minLength: 18)
                Text(transform.name).font(.headline).lineLimit(1)
                Text(transform.summary).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .modifier(Card(isHovered: isHovered))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityHint("Edits this transform")
    }
}

struct TransformEditor: View {
    let settings: Settings
    @State var transform: Transform
    @State private var isImporting = false
    @State private var importProblem: String?
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { !settings.transforms.contains { $0.id == transform.id } }

    private var isComplete: Bool {
        ![transform.name, transform.prompt].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isNew ? "New transform" : "Edit transform").font(.system(size: 18, weight: .semibold, design: .rounded))
            TextField("Name", text: $transform.name, prompt: Text("Name"))
            TextField("Description", text: $transform.summary, prompt: Text("Short description"))

            HStack {
                Text("What should Claude do with the text?").font(.headline)
                Spacer()
                Button("Import from File…") { isImporting = true }.controlSize(.small)
            }
            TextEditor(text: $transform.prompt)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 170)
                .modifier(Card())
                .accessibilityLabel("Instructions")
            if let importProblem { Text(importProblem).font(.caption).foregroundStyle(.red) }

            Picker("Shortcut", selection: $transform.digit) {
                Text("None").tag(Int?.none)
                ForEach(1...9, id: \.self) { digit in Text(label(for: digit)).tag(Int?.some(digit)) }
            }
            .fixedSize()
            if let digit = transform.digit, digit > 4 {
                Text("On a German keyboard, ⌥\(digit) normally types a bracket or symbol. It won't while this is on.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                if !isNew {
                    Button("Delete", role: .destructive) {
                        settings.delete(transform)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    settings.save(transform)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .tint(.selection)
                .disabled(!isComplete)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(22)
        .frame(width: 480)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.plainText]) { result in
            do {
                transform.prompt = try String(contentsOf: result.get(), encoding: .utf8)
                importProblem = nil
            } catch {
                importProblem = "Couldn't read that file. Use a plain text or Markdown file."
            }
        }
    }

    private func label(for digit: Int) -> String {
        let owner = settings.transforms.first { $0.digit == digit && $0.id != transform.id }
        return "⌥\(digit)" + (owner.map { " (now \($0.name))" } ?? "")
    }
}
