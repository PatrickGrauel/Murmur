import Foundation

/// Decides what a stream of key events means for dictating with fn:
/// hold it to talk, or tap it twice to record until the next press.
public struct HotkeyTracker {
    public enum Action: Equatable { case none, start, lock, stop, cancel }

    private enum State: Equatable {
        case idle
        case holding(since: TimeInterval)
        /// Tapped once. Recording goes on in case this becomes a double tap.
        case tapped
        /// Recording hands-free.
        case locked
        /// fn is down but means nothing more; wait for its release.
        case ignoring
    }

    /// Anything shorter is a tap.
    static let holdTime: TimeInterval = 0.3
    /// How long after a tap the second one may follow.
    public static let doubleTapTime: TimeInterval = 0.4

    private var state = State.idle

    public init() {}

    public var isWaitingForSecondTap: Bool { state == .tapped }
    public var isLocked: Bool { state == .locked }

    public mutating func fn(isDown: Bool, otherModifiersDown: Bool, at time: TimeInterval) -> Action {
        switch (state, isDown) {
        case (.idle, true):
            state = otherModifiersDown ? .ignoring : .holding(since: time)
            return otherModifiersDown ? .none : .start
        case (.holding(let since), false):
            let isTap = time - since < Self.holdTime
            state = isTap ? .tapped : .idle
            return isTap ? .none : .stop
        case (.tapped, true):
            state = .locked
            return .lock
        case (.locked, true):
            state = .ignoring
            return .stop
        case (.ignoring, false):
            state = .idle
            return .none
        default:
            return .none
        }
    }

    /// Call `doubleTapTime` after a tap.
    public mutating func secondTapDidNotCome() -> Action {
        guard state == .tapped else { return .none }
        state = .idle
        return .cancel
    }

    /// Any other key or modifier. Hands-free recording carries on, except for Escape.
    public mutating func otherKey(isEscape: Bool = false) -> Action {
        switch state {
        case .holding:
            state = .ignoring
            return .cancel
        case .tapped:
            state = .idle
            return .cancel
        case .locked where isEscape:
            state = .idle
            return .cancel
        default:
            return .none
        }
    }
}
