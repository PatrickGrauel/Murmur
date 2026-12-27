import AppKit
import MurmurCore
import SwiftUI

/// The last text Claude rewrote, word by word.
struct ChangesPage: View {
    let change: TextChange?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader(title: "Changes",
                       detail: "What Claude changed last. It's kept in memory only and gone when you quit.") {}
            if let change {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(change.title).font(.headline)
                        Spacer()
                        Button("Copy Original") { copy(change.before) }
                        Button("Copy Result") { copy(change.after) }
                    }
                    Text(marked(change))
                        .font(.system(size: 14))
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if change.before == change.after {
                        Text("Claude left this as it was.").font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(18)
                .modifier(Card())
            } else {
                Text("Nothing yet. Dictate something with polishing on, or select text and press a transform shortcut.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .modifier(Card())
            }
        }
    }

    private func marked(_ change: TextChange) -> AttributedString {
        change.pieces.reduce(into: AttributedString()) { result, piece in
            switch piece {
            case .same(let text): result += AttributedString(text)
            case .removed(let text):
                var part = AttributedString(text)
                part.foregroundColor = .secondary
                part.strikethroughStyle = .single
                result += part
            case .added(let text):
                var part = AttributedString(text)
                part.backgroundColor = .brandCoral.opacity(0.28)
                result += part
            }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
