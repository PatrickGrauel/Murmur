import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private let hotkey = HotkeyMonitor()
    private let shortcuts = ShortcutCenter()
    private let captureKeys = CaptureKeyTap()
    private var status: StatusController?
    private var pill: RecordingPill?
    private var question: SuggestionPanel?
    private var setup: SetupWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = hiddenMenu()

        let dictation = DictationController(settings: settings)
        let setup = SetupWindow(settings: settings, dictation: dictation)
        self.setup = setup
        let window = MainWindow(settings: settings, dictation: dictation,
                                openSetup: { setup.open() }, openTour: { setup.openTour() })
        let status = StatusController(settings: settings, dictation: dictation,
                                      openWindow: { window.open($0) }, openSetup: { setup.open() })
        dictation.takesDictation = { setup.takesDictation }
        // Shows where Murmur lives from now on.
        setup.onFinish = { status.openSoon() }
        let pill = RecordingPill(settings: settings)
        self.status = status
        self.pill = pill
        dictation.onStateChange = { status.show($0) }
        dictation.onFeedback = { feedback in
            if case .recording(let meter, _) = feedback {
                status.close()
                status.wave(to: meter)
            }
            pill.show(feedback)
        }
        let question = SuggestionPanel(settings: settings) { dictation.answer($0, add: $1) }
        self.question = question
        dictation.onSuggestion = { question.show($0) }
        hotkey.isRecording = { dictation.state == .recording }
        hotkey.onAction = { dictation.handle($0) }
        let capture = ScreenCapture(settings: settings)
        capture.onOutcome = { outcome in
            // The pill belongs to a running recording.
            guard dictation.state != .recording else { return }
            switch outcome {
            case .reading: pill.show(.working)
            case .copied(let text): pill.show(.copied(text))
            case .problem(let text): pill.show(.message(text))
            }
        }
        capture.warmUp()
        shortcuts.onPress = { [settings, hotkey] shortcut in
            hotkey.noteShortcut()
            switch shortcut {
            case .transform(let id):
                if let transform = settings.transforms.first(where: { $0.id == id }) { dictation.transform(transform) }
            case .changes: window.open(.changes)
            }
        }
        shortcuts.follow(settings)
        captureKeys.onPress = { [hotkey] kind in
            hotkey.noteShortcut()
            capture.start(kind)
        }
        captureKeys.follow(settings)
        rememberTarget(for: dictation)

        hotkey.start()
        // Without the permission, trying to watch keys makes macOS ask for it, which is up to the setup.
        if Permissions.accessibility { captureKeys.start() } else { startHotkeyOnceAllowed() }

        // Permissions without any setup mean Murmur was in use before it had one.
        if settings.setup == nil, Permissions.allGranted { settings.setup = .finished }
        if settings.setup == .finished {
            dictation.prepareLanguage()
            Permissions.request()
            // Show what's missing instead of a silent icon.
            if !Permissions.allGranted { status.openSoon() }
        } else {
            setup.open()
        }
    }

    /// Keeps track of the app in front, for when a dictation starts from Murmur's own panel.
    private func rememberTarget(for dictation: DictationController) {
        dictation.fallbackTarget = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app != .current else { return }
            MainActor.assumeIsolated { dictation.fallbackTarget = app }
        }
    }

    /// Lets the hotkey work as soon as Accessibility is granted, without a relaunch.
    private func startHotkeyOnceAllowed() {
        Task {
            while !Permissions.accessibility { try? await Task.sleep(for: .seconds(2)) }
            hotkey.start()
            captureKeys.start()
        }
    }

    /// Never visible, but shortcuts like Cmd+V and Cmd+W only work if a menu provides them.
    private func hiddenMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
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
