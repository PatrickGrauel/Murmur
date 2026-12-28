import AppKit
import MurmurCore

/// What a capture puts on the clipboard.
enum CaptureKind: String, CaseIterable, Codable, CodingKeyRepresentable {
    case text, image

    var title: String { self == .text ? "Copy text" : "Copy image" }

    static let defaultShortcuts: [CaptureKind: KeyShortcut] = [
        .text: KeyShortcut(keyCode: 2, modifiers: .leftCommand, key: "D"),
        .image: KeyShortcut(keyCode: 1, modifiers: .leftCommand, key: "S"),
    ]
}

/// Lets the user select part of the screen and copies its text or the picture.
@MainActor
final class ScreenCapture {
    enum Outcome { case reading, copied(String), problem(String) }

    var onOutcome: ((Outcome) -> Void)?

    private let settings: Settings
    private var isRunning = false

    init(settings: Settings) { self.settings = settings }

    func start(_ kind: CaptureKind) {
        guard !isRunning else { return }
        guard Permissions.screenRecording else {
            Permissions.requestScreenRecording()
            onOutcome?(.problem("Allow Screen Recording for Murmur, then try again"))
            return
        }
        isRunning = true
        Task {
            defer { isRunning = false }
            do {
                // Nil if the user pressed Escape.
                guard let picture = try await Self.select() else { return }
                switch kind {
                case .text: try await copyText(in: picture)
                case .image: copy { $0.setData(picture, forType: .png) }
                }
            } catch {
                onOutcome?(.problem("Couldn't capture: \(error.localizedDescription)"))
            }
        }
    }

    /// Makes the first text capture as quick as later ones.
    func warmUp() {
        guard settings.captureShortcuts[.text] != nil else { return }
        Task { [languages = settings.languages] in await TextRecognizer.warmUp(languages: languages) }
    }

    private func copyText(in picture: Data) async throws {
        onOutcome?(.reading)
        let text = try await TextRecognizer.text(
            in: picture, languages: settings.languages, words: settings.dictionary.map(\.word))
        // The clipboard keeps what it had.
        if text.isEmpty { onOutcome?(.problem("No text found")); return }
        copy(as: "Text copied") { $0.setString(text, forType: .string) }
    }

    private func copy(as message: String = "Image copied", _ write: (NSPasteboard) -> Bool) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        onOutcome?(write(pasteboard) ? .copied(message) : .problem("Couldn't use the clipboard"))
    }

    /// Runs macOS's own area selection. It can only hand over a picture through a file or the
    /// clipboard, so the picture is in a private temporary folder until it has been read.
    private static func select() async throws -> Data? {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "capture-\(UUID().uuidString)")
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        let file = folder.appending(path: "capture.png")

        let tool = Process()
        tool.executableURL = URL(filePath: "/usr/sbin/screencapture")
        // Interactive, without the shutter sound or a window's shadow.
        tool.arguments = ["-i", "-x", "-o", "-t", "png", file.path]
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            tool.terminationHandler = { _ in done.resume() }
            do { try tool.run() } catch {
                tool.terminationHandler = nil
                done.resume(throwing: error)
            }
        }
        return files.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
    }
}
