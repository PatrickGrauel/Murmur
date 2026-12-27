import AppKit
import MurmurCore

/// The menu bar icon and its menu, which is rebuilt each time it opens.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let settings: Settings
    private let dictation: DictationController

    init(settings: Settings, dictation: DictationController) {
        self.settings = settings
        self.dictation = dictation
        super.init()
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        show(.idle)
    }

    func show(_ state: DictationController.State) {
        let (symbol, label) = switch state {
        case .idle: ("mic", "Murmur: idle")
        case .recording: ("mic.fill", "Murmur: recording")
        case .working: ("ellipsis.circle", "Murmur: working")
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.button?.image = state == .recording
            ? image?.withSymbolConfiguration(.init(paletteColors: [.systemRed])) : image
        item.button?.toolTip = label
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(info(status))
        if let notice = dictation.notice { menu.addItem(info(notice)) }
        menu.addItem(.separator())

        for language in Language.allCases {
            let entry = action(language.name) { [weak self] in
                self?.settings.language = language
                self?.dictation.prepareLanguage()
            }
            entry.state = settings.language == language ? .on : .off
            menu.addItem(entry)
        }
        menu.addItem(.separator())

        let polish = action("Polish with Claude") { [settings] in settings.polish.toggle() }
        polish.state = settings.polish ? .on : .off
        menu.addItem(polish)
        menu.addItem(action(Keychain.hasKey ? "Change API Key…" : "Set API Key…") { APIKeyDialog.show() })
        menu.addItem(.separator())

        let copy = action("Copy Last Dictation") { [dictation] in
            guard let text = dictation.lastDictation else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        copy.isEnabled = dictation.lastDictation != nil
        menu.addItem(copy)
        menu.addItem(.separator())

        menu.addItem(permission("Microphone", granted: Permissions.microphone, pane: "Privacy_Microphone"))
        menu.addItem(permission("Accessibility", granted: Permissions.accessibility, pane: "Privacy_Accessibility"))
        menu.addItem(.separator())

        menu.addItem(action("Quit Murmur", key: "q") { NSApp.terminate(nil) })
    }

    private var status: String {
        if let language = dictation.downloading { return "Downloading \(language.name) speech model…" }
        if !Permissions.microphone || !Permissions.accessibility { return "Permissions needed, see below" }
        return switch dictation.state {
        case .idle: "Hold Right Option to dictate"
        case .recording: "Recording…"
        case .working: "Working…"
        }
    }

    private func permission(_ name: String, granted: Bool, pane: String) -> NSMenuItem {
        let entry = action("\(name): \(granted ? "Allowed" : "Not Allowed, Open Settings…")") {
            Permissions.openSettings(pane)
        }
        entry.image = NSImage(
            systemSymbolName: granted ? "checkmark.circle" : "exclamationmark.triangle",
            accessibilityDescription: nil)
        return entry
    }

    private func info(_ title: String) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        return entry
    }

    private func action(_ title: String, key: String = "", _ run: @escaping @MainActor () -> Void) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: #selector(runHandler(_:)), keyEquivalent: key)
        entry.target = self
        entry.representedObject = Handler(run: run)
        return entry
    }

    @objc private func runHandler(_ sender: NSMenuItem) {
        (sender.representedObject as? Handler)?.run()
    }

    private final class Handler {
        let run: @MainActor () -> Void
        init(run: @escaping @MainActor () -> Void) { self.run = run }
    }
}
