import Foundation

public enum Language: String, CaseIterable, Sendable {
    case english = "en-US"
    case german = "de-DE"

    public var name: String {
        switch self {
        case .english: "English"
        case .german: "German"
        }
    }
}
