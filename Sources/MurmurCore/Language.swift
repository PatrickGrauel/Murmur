import Foundation

/// A language you can dictate in, identified by a code like "fr-FR".
public struct Language: RawRepresentable, Codable, Hashable, Sendable {
    public static let english = Language(rawValue: "en-US")
    public static let german = Language(rawValue: "de-DE")

    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    private static let names = Locale(identifier: "en")

    /// "French"
    public var name: String { Self.names.localizedString(forLanguageCode: code) ?? rawValue }

    /// "French (France)"
    public var fullName: String { Self.names.localizedString(forIdentifier: rawValue) ?? rawValue }

    /// "FR"
    public var shortName: String { code.uppercased() }

    public var code: String { Locale(identifier: rawValue).language.languageCode?.identifier ?? rawValue }
}
