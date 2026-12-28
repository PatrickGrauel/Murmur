import MurmurCore
import SwiftUI

struct LanguagesPage: View {
    let settings: Settings
    let dictation: DictationController
    @State private var supported: [Language] = []

    private var isFull: Bool { settings.languages.count >= Transcriber.maximumLanguages }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Languages",
                       detail: "The languages you dictate in. Adding one may download its speech model once.") {
                Menu("Add Language") {
                    ForEach(supported.filter { !settings.languages.contains($0) }, id: \.self) { language in
                        Button(language.fullName) {
                            settings.add(language)
                            dictation.prepareLanguage()
                        }
                    }
                }
                .fixedSize()
                .disabled(isFull)
            }
            VStack(spacing: 0) {
                ForEach(settings.languages, id: \.self) { language in
                    row(language)
                    if language != settings.languages.last { Divider().padding(.leading, 16) }
                }
            }
            .modifier(Card())
            Text(isFull ? "macOS allows \(Transcriber.maximumLanguages) languages at a time. Remove one to add another."
                        : "Pick the language you're about to speak in the menu bar panel. The recording pill shows it too.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .task { supported = await Transcriber.supportedLanguages() }
    }

    private func row(_ language: Language) -> some View {
        HStack(spacing: 12) {
            Text(language.shortName)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.brandIvory)
                .frame(width: 34, height: 22)
                .background(Color.selection, in: .rect(cornerRadius: 6))
            Text(language.fullName)
            Spacer()
            if dictation.downloading == language {
                ProgressView().controlSize(.small)
                Text("Downloading").font(.caption).foregroundStyle(.secondary)
            } else if settings.language == language {
                Text("In use").font(.caption).foregroundStyle(.secondary)
            }
            Button("Remove") { settings.remove(language) }
                .controlSize(.small)
                .disabled(settings.languages.count == 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}
