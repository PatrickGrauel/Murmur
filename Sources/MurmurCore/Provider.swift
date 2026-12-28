import Foundation

/// A company whose API Murmur can use, with the user's own key.
public enum Provider: String, CaseIterable, Sendable {
    case anthropic, openAI

    public var name: String { self == .anthropic ? "Anthropic" : "OpenAI" }

    /// What the service is called in messages.
    var service: String { self == .anthropic ? "Claude" : "OpenAI" }

    var console: String { self == .anthropic ? "Claude Console" : "OpenAI dashboard" }

    public var keyHint: String { self == .anthropic ? "sk-ant-…" : "sk-…" }

    public var keysPage: URL {
        URL(string: self == .anthropic ? "https://platform.claude.com/keys/api-keys" : "https://platform.openai.com/api-keys")!
    }

    var billingPage: URL {
        URL(string: self == .anthropic ? "https://platform.claude.com/spending/billing"
                : "https://platform.openai.com/settings/organization/billing/overview")!
    }

    var limitsPage: URL {
        URL(string: self == .anthropic ? "https://platform.claude.com/spending/spend-limits"
                : "https://platform.openai.com/settings/organization/limits")!
    }
}

/// What turns speech into text.
public enum SpeechEngine: String, CaseIterable, Sendable {
    case apple, openAI

    public var name: String { self == .apple ? "Apple" : "OpenAI" }
}
