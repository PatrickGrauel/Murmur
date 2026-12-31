/// The steps of the first-run setup, in order.
public enum SetupStep: Int, CaseIterable, Sendable {
    case microphone, accessibility, fnKey, language, tryIt, polish, explore

    public var previous: SetupStep? { SetupStep(rawValue: rawValue - 1) }
    public var next: SetupStep? { SetupStep(rawValue: rawValue + 1) }

    /// Where to pick up: the first thing macOS still has to be told, or else the first real choice.
    public static func resuming(microphone: Bool, accessibility: Bool, fnIsFree: Bool) -> SetupStep {
        if !microphone { return .microphone }
        if !accessibility { return .accessibility }
        return fnIsFree ? .language : .fnKey
    }
}
