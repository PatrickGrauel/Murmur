import AppKit
import Vision

/// Reads the text in a picture on this Mac, with Apple's Vision framework.
public enum TextRecognizer {
    /// Returns one line per line of text, or an empty string if there is none.
    /// - Parameter words: Names and words to expect, such as the user's dictionary.
    public static func text(in image: Data, languages: [Language], words: [String] = []) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let supported = Set(request.supportedRecognitionLanguages.map(\.languageCode))
        let wanted = languages.map { Locale.Language(identifier: $0.rawValue) }.filter { supported.contains($0.languageCode) }
        if !wanted.isEmpty { request.recognitionLanguages = wanted }
        request.customWords = words
        return try await request.perform(on: image)
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }

    /// Reads a small made-up picture. The first recognition after an install can take many seconds
    /// while macOS prepares its model, and this gets it out of the way.
    public static func warmUp(languages: [Language]) async {
        guard let picture = picture(of: "Murmur", size: CGSize(width: 400, height: 100)) else { return }
        _ = try? await text(in: picture, languages: languages)
    }

    /// Black text on white, as a PNG.
    static func picture(of text: String, size: CGSize) -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let area = CGRect(origin: .zero, size: size)
        NSColor.white.setFill()
        area.fill()
        (text as NSString).draw(in: area.insetBy(dx: 20, dy: 20), withAttributes: [
            .font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black,
        ])
        return bitmap.representation(using: .png, properties: [:])
    }
}
