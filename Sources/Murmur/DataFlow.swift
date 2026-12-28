import MurmurCore
import SwiftUI

/// Shows where a dictation goes with the current settings, from the voice to the pasted text.
struct DataFlow: View {
    let settings: Settings
    /// Without a key a service isn't used, whatever is chosen.
    @State private var keys: Set<Provider> = []

    var body: some View {
        FlowDiagram(
            speech: settings.speech == .openAI && keys.contains(.openAI) ? .openAI : .apple,
            cleanup: settings.autoTransform?.name ?? "Cleanup", model: usesModel ? settings.model : nil)
            .task {
                while !Task.isCancelled {
                    keys = Set(Provider.allCases.filter { Keychain.hasKey(for: $0) })
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private var usesModel: Bool {
        (settings.polish || settings.autoTransform != nil) && keys.contains(settings.model.provider)
    }
}

struct FlowDiagram: View {
    let speech: SpeechEngine
    let cleanup: String
    /// Nil when the text isn't cleaned up.
    let model: TextModel?

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            step("mic.fill", "Your voice", nil, "Recorded on this Mac")
            arrow
            step("waveform", "Speech to text", speech == .openAI ? OpenAITranscriber.model : "Apple",
                 speech == .openAI ? "Recording goes to OpenAI" : "Stays on this Mac", isSent: speech == .openAI)
            arrow
            if let model {
                step("sparkles", cleanup, model.name, "Text goes to \(model.provider.name)", isSent: true)
            } else {
                step("sparkles", "No cleanup", nil, "Text stays as heard").opacity(0.5)
            }
            arrow
            step("text.cursor", "Your app", nil, "Pasted at the cursor")
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: speech)
        .animation(.snappy, value: model)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            .frame(height: 38)
            .accessibilityHidden(true)
    }

    /// Coral with a cloud means that something leaves the Mac.
    private func step(_ symbol: String, _ title: String, _ model: String?, _ detail: String, isSent: Bool = false) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(isSent ? Color.brandCoral : .primary)
                .frame(width: 38, height: 38)
                .background(isSent ? AnyShapeStyle(Color.brandCoral.opacity(0.15)) : AnyShapeStyle(.primary.opacity(0.07)),
                            in: .rect(cornerRadius: 10))
                .overlay(alignment: .topTrailing) {
                    if isSent { Image(systemName: "cloud.fill").font(.system(size: 10)).foregroundStyle(Color.brandCoral).offset(x: 5, y: -4) }
                }
                .padding(.bottom, 3)
            Text(title).font(.caption.weight(.semibold))
            if let model { Text(model).font(.caption2.weight(.medium)) }
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
