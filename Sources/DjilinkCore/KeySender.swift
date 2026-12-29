import CoreGraphics

/// Posts the events of an `Action`.
@MainActor public final class KeySender {
    private let scheduler: any Scheduler
    private let canPost: () -> Bool
    private let post: (CGEvent) -> Void
    private var held: [UInt64: CGEvent] = [:]
    private var nextID: UInt64 = 0

    public init(scheduler: any Scheduler = MainScheduler(),
                canPost: @escaping () -> Bool = { CGPreflightPostEventAccess() },
                post: @escaping (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }) {
        self.scheduler = scheduler
        self.canPost = canPost
        self.post = post
    }

    /// Returns false when nothing could be posted.
    @discardableResult public func send(_ action: Action) -> Bool {
        let specs = action.events
        guard !specs.isEmpty, canPost() else { return false }
        let source = CGEventSource(stateID: .hidSystemState)
        // Both events are built before the first is posted, so a press is never left without its release.
        let events = specs.compactMap { Self.event($0, source: source) }
        guard events.count == specs.count else { return false }
        releaseAll()
        if specs[0].flagsChanged {
            post(events[0])
            nextID += 1
            let id = nextID
            held[id] = events[1]
            scheduler.schedule(after: .milliseconds(50)) { [self] in
                if let up = held.removeValue(forKey: id) { post(up) }
            }
        } else {
            events.forEach(post)
        }
        return true
    }

    /// Releases any modifier still held. Call before quitting.
    public func releaseAll() {
        let ups = held.values
        held = [:]
        ups.forEach(post)
    }

    private static func event(_ spec: KeyEventSpec, source: CGEventSource?) -> CGEvent? {
        let e = CGEvent(keyboardEventSource: source, virtualKey: spec.keyCode, keyDown: spec.keyDown)
        if spec.flagsChanged { e?.type = .flagsChanged }
        e?.flags = CGEventFlags(rawValue: spec.flags)
        return e
    }
}
