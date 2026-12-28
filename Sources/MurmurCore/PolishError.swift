import Foundation

public enum PolishError: Error, Equatable, Sendable {
    case noKey
    case capReached
    case outOfCredit
    case billing
    case spendLimit
    /// Invalid, revoked or expired: the API answers all three the same way.
    case keyRejected
    case keyNeedsWorkspace
    case notPermitted
    case rateLimited
    case unavailable(Int)
    case http(Int)
    case timedOut
    case offline
    case refused
    case unusableReply

    /// One short line for the pill. Never contains dictated text or the key.
    public var message: String {
        switch self {
        case .noKey: "no API key set"
        case .capReached: "monthly spending cap reached"
        case .outOfCredit: "your API credit has run out"
        case .billing: "there's a problem with your API billing"
        case .spendLimit: "your API spend limit is reached"
        case .keyRejected: "API key is invalid or expired"
        case .keyNeedsWorkspace: "API key isn't tied to a workspace"
        case .notPermitted: "API key isn't allowed to use Claude"
        case .rateLimited: "too many requests, try again shortly"
        case .unavailable(let code): "Claude is unavailable right now (\(code))"
        case .http(let code): "API error \(code)"
        case .timedOut: "Claude took too long"
        case .offline: "couldn't reach Claude"
        case .refused: "Claude declined the request"
        case .unusableReply: "unusable reply from Claude"
        }
    }

    /// What to do about a problem that won't go away by itself.
    public struct Remedy: Equatable, Sendable {
        public let title: String, advice: String, button: String, url: URL
    }

    /// Set for account and key problems. Everything else may well work next time.
    public var remedy: Remedy? {
        switch self {
        case .outOfCredit:
            Remedy(title: "Your API credit has run out", advice: "Add credit in the Claude Console.",
                   button: "Open Billing", url: Self.billingPage)
        case .billing:
            Remedy(title: "Problem with your API billing", advice: "Check your payment details in the Claude Console.",
                   button: "Open Billing", url: Self.billingPage)
        case .spendLimit:
            Remedy(title: "API spend limit reached", advice: "Raise the limit in the Claude Console, or wait until it resets.",
                   button: "Open Limits", url: URL(string: "https://platform.claude.com/spending/spend-limits")!)
        case .keyRejected:
            Remedy(title: "API key is invalid or expired", advice: "Use Change… below to paste it again or add a new one.",
                   button: "Open API Keys", url: Self.keysPage)
        case .keyNeedsWorkspace:
            Remedy(title: "API key isn't tied to a workspace", advice: "Create one scoped to a single workspace, then add it with Change… below.",
                   button: "Open API Keys", url: Self.keysPage)
        case .notPermitted:
            Remedy(title: "API key isn't allowed to use Claude", advice: "Check the key and its workspace in the Claude Console.",
                   button: "Open API Keys", url: Self.keysPage)
        default: nil
        }
    }

    private static let billingPage = URL(string: "https://platform.claude.com/spending/billing")!
    private static let keysPage = URL(string: "https://platform.claude.com/keys/api-keys")!

    /// Reads an error response. See platform.claude.com/docs/en/api/errors.
    init(status: Int, body: Data) {
        struct Reply: Decodable {
            struct Details: Decodable { let error_code: String? }
            struct Problem: Decodable { let message: String?, details: Details? }
            let error: Problem
        }
        let problem = (try? JSONDecoder().decode(Reply.self, from: body))?.error
        let text = problem?.message ?? ""
        // These have no error code, so the documented wording is the only way to recognize them.
        // If it ever changes, the status below still gives a message.
        if text.localizedCaseInsensitiveContains("credit balance is too low") {
            self = .outOfCredit
            return
        }
        if status == 400, text.hasPrefix("You have reached your specified") {
            self = .spendLimit
            return
        }
        if status == 400, text.contains("not scoped to a workspace") {
            self = .keyNeedsWorkspace
            return
        }
        self = switch status {
        case 401: .keyRejected
        case 402: .billing
        case 403: .notPermitted
        case 429: problem?.details?.error_code == "enforced_spend_limit_reached" ? .spendLimit : .rateLimited
        case 500...: .unavailable(status)
        default: .http(status)
        }
    }
}
