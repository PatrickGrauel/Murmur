import AppKit

/// A copy of everything on a pasteboard, so it can be put back after pasting.
public struct ClipboardSnapshot {
    private let items: [[(NSPasteboard.PasteboardType, Data)]]

    public init(of pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    public func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let restored = items.filter { !$0.isEmpty }.map { contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            return item
        }
        if !restored.isEmpty { pasteboard.writeObjects(restored) }
    }

    /// Puts dictated text on the pasteboard, marked so that clipboard managers don't
    /// record it and Universal Clipboard doesn't send it to other devices.
    public static func writeTemporary(_ text: String, to pasteboard: NSPasteboard) {
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        for marker in ["org.nspasteboard.TransientType", "org.nspasteboard.ConcealedType"] {
            item.setData(Data(), forType: .init(marker))
        }
        pasteboard.writeObjects([item])
    }
}
