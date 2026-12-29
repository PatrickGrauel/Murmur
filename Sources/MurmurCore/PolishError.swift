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
    public func message(for provider: Provider) -> String {
        let service = provider.service
        return switch self {
        case .noKey: "no \(provider.name) API key"
        case .capReached: "monthly spending cap reached"
        case .outOfCredit: "your \(provider.name) API credit has run out"
        case .billing: "there's a problem with your \(provider.name) API billing"
        case .spendLimit: "your \(provider.name) API spend limit is reached"
        case .keyRejected: "\(provider.name) API key is invalid or expired"
        case .keyNeedsWorkspace: "API key isn't tied to a workspace"
        case .notPermitted: "API key isn't allowed to use \(service)"
        case .rateLimited: "too many requests, try again shortly"
        case .unavailable(let code): "\(service) is unavailable right now (\(code))"
        case .http(let code): "\(service) API error \(code)"
        case .timedOut: "\(service) took too long"
        case .offline: "couldn't reach \(service)"
        case .refused: "\(service) declined the request"
        case .unusableReply: "unusable reply from \(service)"
        }
    }

    /// What to do about a problem that won't go away by itself.
    public struct Remedy: Equatable, Sendable {
        public let title: String, advice: String, button: String, url: URL
        /// Whether another key can solve it.
        public var isAboutKey = false
    }

    /// Set for account and key problems. Everything else may well work next time.
    public func remedy(for provider: Provider) -> Remedy? {
        let name = provider.name, console = provider.console
        return switch self {
        case .outOfCredit:
            Remedy(title: "Your \(name) API credit has run out", advice: "Add credit in the \(console).",
                   button: "Open Billing", url: provider.billingPage)
        case .billing:
            Remedy(title: "Problem with your \(name) API billing", advice: "Check your payment details in the \(console).",
                   button: "Open Billing", url: provider.billingPage)
        case .spendLimit:
            Remedy(title: "\(name) API spend limit reached", advice: "Raise the limit in the \(console), or wait until it resets.",
                   button: "Open Limits", url: provider.limitsPage)
        case .keyRejected:
            Remedy(title: "\(name) API key is invalid or expired", advice: "Paste it again or add a new one under API Keys.",
                   button: "Open \(console)", url: provider.keysPage, isAboutKey: true)
        case .keyNeedsWorkspace:
            Remedy(title: "API key isn't tied to a workspace", advice: "Create one scoped to a single workspace, then add it under API Keys.",
                   button: "Open \(console)", url: provider.keysPage, isAboutKey: true)
        case .notPermitted:
            Remedy(title: "API key isn't allowed to use \(provider.service)", advice: "Check the key and its permissions in the \(console).",
                   button: "Open \(console)", url: provider.keysPage, isAboutKey: true)
        default: nil
        }
    }

    /// Reads an error response from OpenAI. See developers.openai.com/api/docs/guides/error-codes.
    init(openAIStatus status: Int, body: Data) {
        struct Reply: Decodable {
            struct Problem: Decodable { let code: String?, type: String? }
            let error: Problem
        }
        let problem = (try? JSONDecoder().decode(Reply.self, from: body))?.error
        let code = problem?.code ?? ""
        self = switch status {
        case 401: .keyRejected
        case 403: .notPermitted
        // Account problems share a status with ordinary rate limits.
        case 429 where code.hasSuffix("_limit_exceeded") && code != "rate_limit_exceeded": .spendLimit
        case 429 where [code, problem?.type].contains("insufficient_quota") || code == "credit_balance_exhausted": .outOfCredit
        case 429: .rateLimited
        case 500...: .unavailable(status)
        default: .http(status)
        }
    }

    /// Reads an error response from Anthropic. See platform.claude.com/docs/en/api/errors.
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
