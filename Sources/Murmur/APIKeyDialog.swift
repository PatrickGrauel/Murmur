import AppKit

@MainActor
enum APIKeyDialog {
    static func show() {
        let hasKey = Keychain.hasKey
        let alert = NSAlert()
        alert.messageText = "Claude API key"
        alert.informativeText = "Create a key at platform.claude.com/keys/api-keys. "
            + "It is stored in your Mac's Keychain and only sent to api.anthropic.com."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.placeholderString = hasKey ? "Enter a new key" : "sk-ant-…"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        if hasKey { alert.addButton(withTitle: "Remove Key") }
        alert.window.initialFirstResponder = field

        NSApp.activate(ignoringOtherApps: true)
        let choice = alert.runModal()
        let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if choice == .alertFirstButtonReturn, !key.isEmpty {
                try Keychain.save(key)
            } else if choice == .alertThirdButtonReturn {
                try Keychain.save("")
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
