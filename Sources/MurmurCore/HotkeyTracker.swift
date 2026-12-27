/// Decides what a stream of key events means for push-to-talk on Right Option.
public struct HotkeyTracker {
    public enum Action: Equatable { case none, start, stop, cancel }

    private enum State {
        case idle
        case holding
        /// Right Option is down but being used for something else; wait for its release.
        case ignoring
    }

    private var state = State.idle

    public init() {}

    public mutating func rightOption(isDown: Bool, otherModifiersDown: Bool) -> Action {
        switch (state, isDown) {
        case (.idle, true):
            state = otherModifiersDown ? .ignoring : .holding
            return otherModifiersDown ? .none : .start
        case (.holding, false):
            state = .idle
            return .stop
        case (_, false):
            state = .idle
            return .none
        case (_, true):
            return .none
        }
    }

    /// Any other key or modifier.
    public mutating func otherKey() -> Action {
        guard state == .holding else { return .none }
        state = .ignoring
        return .cancel
    }
}
