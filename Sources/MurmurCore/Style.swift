import Foundation

/// How dictated text is written.
public enum WritingStyle: String, CaseIterable, Codable, Sendable {
    case formal, casual, veryCasual

    var instructions: String {
        switch self {
        case .formal:
            "Use standard capitalization and full punctuation."
        case .casual:
            """
            The speaker is writing a casual message. Use standard capitalization but light punctuation: leave out \
            commas that aren't needed to understand the sentence, and the full stop at the very end. Keep question marks. \
            Example: Hey are you free for lunch tomorrow? Let's do 12 if that works for you
            """
        case .veryCasual:
            """
            The speaker is writing a very casual message. Write everything in lowercase, including sentence starts, \
            "i", names and nouns in languages like German; only acronyms keep their capitals. Use light punctuation: leave out commas that \
            aren't needed to understand the sentence, and the full stop at the very end. Keep question marks. \
            Example: hey are you free for lunch tomorrow? let's do 12 if that works for you
            """
        }
    }
}

/// The kind of app the text goes to. Each one has its own style.
public enum WritingContext: String, CaseIterable, Codable, Sendable {
    case personal, work, email, other

    public var defaultStyle: WritingStyle { self == .personal ? .casual : .formal }

    /// Apps recognized without any setup.
    public static let knownApps: [String: WritingContext] = [
        "com.apple.MobileSMS": .personal,
        "net.whatsapp.WhatsApp": .personal,
        "ru.keepcoder.Telegram": .personal,
        "com.tdesktop.Telegram": .personal,
        "com.hnc.Discord": .personal,
        "org.whispersystems.signal-desktop": .personal,
        "com.tinyspeck.slackmacgap": .work,
        "com.microsoft.teams2": .work,
        "us.zoom.xos": .work,
        "Mattermost.Desktop": .work,
        "com.apple.mail": .email,
        "com.microsoft.Outlook": .email,
        "com.readdle.SparkDesktop": .email,
        "com.superhuman.electron": .email,
        "com.mimestream.Mimestream": .email,
        "org.mozilla.thunderbird": .email,
    ]

    private static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac",
        "com.brave.Browser", "company.thebrowser.Browser", "company.thebrowser.dia", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
    ]

    private static let websites: [String: WritingContext] = [
        "whatsapp": .personal, "whatsapp web": .personal, "telegram": .personal, "telegram web": .personal,
        "discord": .personal, "instagram": .personal, "messenger": .personal,
        "slack": .work, "microsoft teams": .work, "linkedin": .work, "google chat": .work,
        "gmail": .email, "outlook": .email, "proton mail": .email, "gmx": .email, "web.de": .email,
    ]

    /// Whether the window title is needed to tell what the user is writing.
    public static func isBrowser(_ bundleID: String?) -> Bool { bundleID.map(browsers.contains) ?? false }

    /// - Parameter custom: The user's own choices, which win over everything else.
    public static func of(bundleID: String?, windowTitle: String? = nil, custom: [String: WritingContext] = [:]) -> WritingContext {
        guard let bundleID else { return .other }
        if let context = custom[bundleID] ?? knownApps[bundleID] { return context }
        guard isBrowser(bundleID), let windowTitle else { return .other }
        // Titles look like "Inbox (3) - me@example.com - Gmail" or "(2) WhatsApp". Only whole
        // parts count, so an article about Slack isn't mistaken for Slack.
        for part in windowTitle.components(separatedBy: [" - ", " | ", " – ", " • ", " — "]) {
            let name = part.replacing(/^\(\d+\+?\)\s*/, with: "").trimmingCharacters(in: .whitespaces).lowercased()
            if let context = websites[name] { return context }
        }
        return .other
    }
}

private extension String {
    func components(separatedBy separators: [String]) -> [String] {
        separators.reduce([self]) { parts, separator in parts.flatMap { $0.components(separatedBy: separator) } }
    }
}
