import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private let hotkey = HotkeyMonitor()
    private var menu: StatusMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = editMenu()

        let dictation = DictationController(settings: settings)
        let menu = StatusMenu(settings: settings, dictation: dictation)
        self.menu = menu
        dictation.onStateChange = { menu.show($0) }
        hotkey.onAction = { dictation.handle($0) }

        dictation.prepareLanguage()
        Permissions.request()
        hotkey.start()
        if !Permissions.accessibility { startHotkeyOnceAllowed() }
    }

    /// Lets the hotkey work as soon as Accessibility is granted, without a relaunch.
    private func startHotkeyOnceAllowed() {
        Task {
            while !Permissions.accessibility { try? await Task.sleep(for: .seconds(2)) }
            hotkey.start()
        }
    }

    /// Never visible, but Cmd+V in the API key field only works if a menu provides it.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
