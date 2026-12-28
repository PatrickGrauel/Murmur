import AppKit
import Carbon.HIToolbox
import MurmurCore

/// Option+digit for transforms and Option+O for changes. macOS hands these keys to Murmur
/// instead of the app in front, so no special character is typed.
@MainActor
final class ShortcutCenter {
    enum Shortcut: Equatable { case transform(UUID), changes }

    var onPress: ((Shortcut) -> Void)?

    private var registered: [(reference: EventHotKeyRef, shortcut: Shortcut)] = []
    private var handler: EventHandlerRef?

    private static let digitKeys = [1: kVK_ANSI_1, 2: kVK_ANSI_2, 3: kVK_ANSI_3, 4: kVK_ANSI_4, 5: kVK_ANSI_5,
                                    6: kVK_ANSI_6, 7: kVK_ANSI_7, 8: kVK_ANSI_8, 9: kVK_ANSI_9]

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let center = Unmanaged<ShortcutCenter>.fromOpaque(context!).takeUnretainedValue()
            let index = Int(id.id)
            // Carbon calls this on the main thread.
            MainActor.assumeIsolated {
                if center.registered.indices.contains(index) { center.onPress?(center.registered[index].shortcut) }
            }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Keeps the shortcuts in step with the settings.
    func follow(_ settings: Settings) {
        withObservationTracking {
            register(settings.transformsOn && !settings.isChoosingShortcut ? settings.transforms : nil)
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow(settings) }
        }
    }

    private func register(_ transforms: [Transform]?) {
        registered.forEach { UnregisterEventHotKey($0.reference) }
        registered = []
        guard let transforms else { return }
        for transform in transforms {
            if let key = transform.digit.flatMap({ Self.digitKeys[$0] }) { add(key, .transform(transform.id)) }
        }
        add(kVK_ANSI_O, .changes)
    }

    private func add(_ key: Int, _ shortcut: Shortcut) {
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x4D75_726D, id: UInt32(registered.count))
        RegisterEventHotKey(UInt32(key), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &reference)
        if let reference { registered.append((reference, shortcut)) }
    }
}
