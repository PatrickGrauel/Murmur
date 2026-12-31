import AppKit
import MurmurCore
import SwiftUI
import UniformTypeIdentifiers

extension WritingContext {
    var title: String {
        switch self {
        case .personal: "Personal messages"
        case .work: "Work messages"
        case .email: "Email"
        case .other: "Everything else"
        }
    }

    var explanation: String {
        switch self {
        case .personal: "Also WhatsApp, Telegram, Discord, Instagram and Messenger in your browser"
        case .work: "Also Slack, Teams, LinkedIn and Google Chat in your browser"
        case .email: "Also Gmail, Outlook, Proton Mail, GMX and WEB.DE in your browser"
        case .other: "Every app and website that isn't in one of the other groups"
        }
    }
}

extension WritingStyle {
    var title: String {
        switch self {
        case .formal: "Formal"
        case .casual: "Casual"
        case .veryCasual: "Very casual"
        }
    }

    var detail: String {
        switch self {
        case .formal: "Capitals, full punctuation"
        case .casual: "Capitals, light punctuation"
        case .veryCasual: "No capitals, light punctuation"
        }
    }

    /// A different message for every card, typical for the kind of app.
    func example(for context: WritingContext, in language: Language) -> String {
        let examples = switch language.code {
        case "de": Self.germanExamples
        case "fr": Self.frenchExamples
        default: Self.englishExamples
        }
        return examples[context]?[self] ?? ""
    }

    private typealias Examples = [WritingContext: [WritingStyle: String]]

    private static let englishExamples: Examples = [
        .personal: [
            .formal: "Hi Mom, we landed safely. The flight was long, but the kids slept most of the way.",
            .casual: "Just saw your photos, the beach looks amazing! Call me when you're back",
            .veryCasual: "running 10 min late, can you order me a coffee? thanks",
        ],
        .work: [
            .formal: "Good morning, Anna. The report is ready, and I've added the numbers for March.",
            .casual: "Quick heads up, the client moved the call to Thursday. Does 3 still work for you?",
            .veryCasual: "pushed the fix, looks good on my end. can you check?",
        ],
        .email: [
            .formal: "Dear Mr. Miller,\n\nThank you for your offer. I will reply by Friday.\n\nKind regards",
            .casual: "Hi Tom,\n\nThanks for the slides, they look great! I'll send my notes tonight",
            .veryCasual: "hey sam,\n\ngot the tickets, see you saturday at the station",
        ],
        .other: [
            .formal: "Next steps: finish the draft, ask Julia for feedback, and book the room.",
            .casual: "Idea for the trip: take the night train and skip the hotel",
            .veryCasual: "buy milk, eggs and coffee. call the dentist",
        ],
    ]

    private static let germanExamples: Examples = [
        .personal: [
            .formal: "Hallo Mama, wir sind gut gelandet. Der Flug war lang, aber die Kinder haben geschlafen.",
            .casual: "Hab gerade deine Fotos gesehen, der Strand sieht super aus! Ruf an wenn du zurück bist",
            .veryCasual: "bin 10 min zu spät, bestellst du mir einen kaffee? danke",
        ],
        .work: [
            .formal: "Guten Morgen, Anna. Der Bericht ist fertig, und die Zahlen für März sind drin.",
            .casual: "Kurze Info, der Kunde hat den Call auf Donnerstag verschoben. Passt dir 15 Uhr noch?",
            .veryCasual: "fix ist drin, sieht bei mir gut aus. schaust du mal drüber?",
        ],
        .email: [
            .formal: "Sehr geehrter Herr Müller,\n\nvielen Dank für Ihr Angebot. Ich melde mich bis Freitag.",
            .casual: "Hi Tom,\n\ndanke für die Folien, die sehen klasse aus! Meine Notizen kommen heute Abend",
            .veryCasual: "hey sam,\n\nhab die tickets, wir sehen uns samstag am bahnhof",
        ],
        .other: [
            .formal: "Nächste Schritte: den Entwurf fertigstellen, Julia fragen und den Raum buchen.",
            .casual: "Idee für die Reise: Nachtzug nehmen und das Hotel sparen",
            .veryCasual: "milch, eier und kaffee kaufen. zahnarzt anrufen",
        ],
    ]

    private static let frenchExamples: Examples = [
        .personal: [
            .formal: "Bonjour maman, nous sommes bien arrivés. Le vol était long, mais les enfants ont dormi.",
            .casual: "Je viens de voir tes photos, la plage est magnifique ! Appelle-moi quand tu rentres",
            .veryCasual: "j'ai 10 min de retard, tu me commandes un café ? merci",
        ],
        .work: [
            .formal: "Bonjour Anna. Le rapport est prêt, et j'ai ajouté les chiffres de mars.",
            .casual: "Petite info, le client a déplacé l'appel à jeudi. 15 h te va toujours ?",
            .veryCasual: "c'est corrigé, tout marche chez moi. tu peux vérifier ?",
        ],
        .email: [
            .formal: "Monsieur Martin,\n\nMerci pour votre offre. Je vous répondrai d'ici vendredi.\n\nCordialement",
            .casual: "Salut Tom,\n\nMerci pour les slides, elles sont super ! Je t'envoie mes notes ce soir",
            .veryCasual: "salut sam,\n\nj'ai les billets, on se voit samedi à la gare",
        ],
        .other: [
            .formal: "Prochaines étapes : finir le brouillon, demander l'avis de Julie et réserver la salle.",
            .casual: "Idée pour le voyage : prendre le train de nuit et éviter l'hôtel",
            .veryCasual: "acheter du lait, des œufs et du café. appeler le dentiste",
        ],
    ]
}

struct StylePage: View {
    @Bindable var settings: Settings
    @State var context = WritingContext.personal

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Style", detail: "Murmur notices which app you're writing in and matches the tone.") {}

            if !settings.polish {
                HStack {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.brandCoral)
                    Text("Styles need polishing, which is turned off.")
                    Spacer()
                    Button("Turn On") { settings.polish = true }
                }
                .padding(12)
                .modifier(Card())
            }

            Picker("Kind of app", selection: $context) {
                ForEach(WritingContext.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.segmented).tint(.selection)
            .labelsHidden()
            .buttonSizing(.flexible)
            .controlSize(.large)

            HStack(alignment: .top, spacing: 14) {
                ForEach(WritingStyle.allCases, id: \.self) { style in
                    StyleCard(style: style, example: style.example(for: context, in: settings.language),
                              isSelected: settings.style(for: context) == style) {
                        settings.setStyle(style, for: context)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            AppGroup(settings: settings, context: context)

            CleanupPromptCard(settings: settings)
        }
    }
}

private struct CleanupPromptCard: View {
    let settings: Settings
    @State private var isEditing = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Cleanup prompt").font(.headline)
                Text(settings.cleanupPrompt == nil ? "What the AI is told to do with your dictations, in every style"
                        : "Customized. Used for your dictations in every style")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Edit Prompt…") { isEditing = true }
        }
        .padding(16)
        .modifier(Card())
        .sheet(isPresented: $isEditing) {
            CleanupPromptEditor(settings: settings, text: settings.cleanupPrompt ?? Polisher.defaultPrompt)
        }
    }
}

private struct CleanupPromptEditor: View {
    let settings: Settings
    @State var text: String
    @Environment(\.dismiss) private var dismiss

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Cleanup prompt").font(.system(size: 18, weight: .semibold, design: .rounded))
                Text("Haiku and GPT Luna both get this. Murmur adds the style, your dictionary and the context by itself. If a reply is much longer than what you said, your words are pasted without cleanup.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 340)
                .modifier(Card())
                .accessibilityLabel("Cleanup prompt")
            HStack {
                // Only fills in the text, so Cancel still brings the user's own prompt back.
                Button("Reset to Default") { text = Polisher.defaultPrompt }
                    .disabled(text == Polisher.defaultPrompt)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    settings.setCleanupPrompt(text)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .tint(.selection)
                .disabled(isEmpty)
            }
        }
        .padding(22)
        .frame(width: 600)
    }
}

private struct StyleCard: View {
    let style: WritingStyle
    let example: String
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(style.title).font(.headline)
                    Spacer()
                    if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brandCoral) }
                }
                Text(style.detail).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 22)
                Text(example)
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .foregroundStyle(Color.brandIvory)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.selection, in: .rect(
                        topLeadingRadius: 14, bottomLeadingRadius: 14, bottomTrailingRadius: 4, topTrailingRadius: 14))
            }
            .padding(16)
            .frame(maxHeight: .infinity, alignment: .top)
            .modifier(Card(isSelected: isSelected, isHovered: isHovered))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The apps in a group, with their real icons, and a way to add more.
private struct AppGroup: View {
    let settings: Settings
    let context: WritingContext

    private struct InstalledApp: Identifiable {
        let id: String, name: String, icon: NSImage, isCustom: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Used in").font(.headline)
            HStack(spacing: 12) {
                ForEach(apps) { app in
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 38, height: 38)
                        .help(app.name)
                        .accessibilityLabel(app.name)
                        .contextMenu {
                            if app.isCustom { Button("Remove \(app.name)") { settings.assign(app.id, to: nil) } }
                        }
                }
                Button("Add App…", systemImage: "plus", action: chooseApp)
            }
            Text(context.explanation).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var apps: [InstalledApp] {
        let known = WritingContext.knownApps.filter { $0.value == context && settings.apps[$0.key] == nil }.keys
        let custom = settings.apps.filter { $0.value == context }.keys
        return (known.map { ($0, false) } + custom.map { ($0, true) }).compactMap { id, isCustom in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            return InstalledApp(id: id, name: FileManager.default.displayName(atPath: url.path),
                                icon: NSWorkspace.shared.icon(forFile: url.path), isCustom: isCustom)
        }
        .sorted { $0.name < $1.name }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.prompt = "Add"
        panel.message = "Choose an app for \(context.title.lowercased())"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        settings.assign(id, to: context)
    }
}
