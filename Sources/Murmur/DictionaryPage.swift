import MurmurCore
import SwiftUI

struct DictionaryPage: View {
    @Bindable var settings: Settings
    let dictation: DictationController
    @State private var editing: DictionaryEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Dictionary", detail: "Names and words that Murmur often gets wrong.") {
                Button("Add Word", systemImage: "plus") { editing = DictionaryEntry(word: "") }
                    .buttonStyle(.borderedProminent)
                    .tint(.selection)
            }
            if settings.dictionary.isEmpty {
                Text("No words yet. Add a name, and how it usually comes out wrong.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .modifier(Card())
            } else {
                VStack(spacing: 0) {
                    ForEach(settings.dictionary) { entry in
                        row(entry)
                        if entry.id != settings.dictionary.last?.id { Divider().padding(.leading, 16) }
                    }
                }
                .modifier(Card())
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Suggest words I correct").font(.headline)
                    Text("For a minute after pasting, Murmur checks that text field for names you fix by typing and asks before adding one. This happens on your Mac.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("Suggest words I correct", isOn: $settings.suggestsWords).labelsHidden().toggleStyle(.switch)
            }
            .padding(16)
            .modifier(Card())
            .onChange(of: settings.suggestsWords) { if !settings.suggestsWords { dictation.stopSuggesting() } }
            Text("Claude gets this list with every dictation it polishes and uses a word where it sounds right and fits. Keep it to words that really come out wrong: a long list makes mistakes more likely.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(item: $editing) { DictionaryEditor(settings: settings, entry: $0) }
    }

    private func row(_ entry: DictionaryEntry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.word).font(.headline)
                if !entry.heardAs.isEmpty {
                    Text("Replaces \(entry.heardAs.joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                if !entry.seenAs.isEmpty {
                    Text("Claude watches for \(entry.seenAs.joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            Button("Edit…") { editing = entry }.accessibilityLabel("Edit \(entry.word)")
            Button("Remove") { settings.delete(entry) }.accessibilityLabel("Remove \(entry.word)")
        }
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

struct DictionaryEditor: View {
    let settings: Settings
    let entry: DictionaryEntry
    @State private var word: String
    @State private var heardAs: String
    @State private var seenAs: [String]
    @Environment(\.dismiss) private var dismiss

    init(settings: Settings, entry: DictionaryEntry) {
        self.settings = settings
        self.entry = entry
        _word = State(initialValue: entry.word)
        _heardAs = State(initialValue: entry.heardAs.joined(separator: ", "))
        _seenAs = State(initialValue: entry.seenAs)
    }

    private var tidyWord: String { DictionaryEntry.tidy(word) }

    private var isTaken: Bool {
        settings.dictionary.contains { $0.id != entry.id && $0.word.lowercased() == tidyWord.lowercased() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(entry.word.isEmpty ? "New word" : "Edit word").font(.system(size: 18, weight: .semibold, design: .rounded))
            VStack(alignment: .leading, spacing: 5) {
                Text("Correct spelling").font(.headline)
                TextField("Correct spelling", text: $word, prompt: Text("Agung"))
                if isTaken { Text("This word is already in your dictionary.").font(.caption).foregroundStyle(.red) }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Often heard as (optional)").font(.headline)
                TextField("Often heard as", text: $heardAs, prompt: Text("Akun, a gung"))
                Text("Separate with commas. Murmur replaces these every time, even without Claude, so don't list words you also use normally.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !seenAs.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("Learned from your edits: \(seenAs.joined(separator: ", ")). Claude decides when to replace these.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Forget") { seenAs = [] }.controlSize(.small)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    let swaps = DictionaryEntry.mishearings(from: heardAs, of: tidyWord)
                    settings.save(DictionaryEntry(
                        id: entry.id, word: tidyWord, heardAs: swaps, seenAs: seenAs.filter { !swaps.contains($0) }))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .tint(.selection)
                .disabled(tidyWord.isEmpty || isTaken)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(22)
        .frame(width: 420)
    }
}
