import MurmurCore
import SwiftUI

/// Stays in the panel until Claude works again or the key changes.
struct APIProblemCard: View {
    let remedy: PolishError.Remedy

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.brandCoral)
            VStack(alignment: .leading, spacing: 3) {
                Text(remedy.title).font(.headline)
                Text("\(remedy.advice) Until then, dictations are pasted as Apple's speech recognition heard them.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link(remedy.button, destination: remedy.url)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.brandCoral.opacity(0.12), in: .rect(cornerRadius: 10))
    }
}
