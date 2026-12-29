/// Delayed work, injected so that key release can be tested without waiting.
@MainActor public protocol Scheduler {
    /// Runs `body` on the main actor after `delay`.
    func schedule(after delay: Duration, _ body: @escaping @MainActor () -> Void)
}

public struct MainScheduler: Scheduler {
    public init() {}
    public func schedule(after delay: Duration, _ body: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: delay, tolerance: .milliseconds(5))
            body()
        }
    }
}
