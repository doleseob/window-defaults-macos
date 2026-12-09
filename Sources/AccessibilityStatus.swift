import Foundation

struct AccessibilityStatus {
    enum State: Equatable { case checking, granted, unavailable }

    private(set) var state: State = .checking
    private var firstDeniedAt: TimeInterval?

    mutating func update(trusted: Bool, now: TimeInterval, userInitiated: Bool = false) -> State {
        if trusted {
            state = .granted
            firstDeniedAt = nil
        } else {
            if firstDeniedAt == nil { firstDeniedAt = now }
            if state == .granted { state = .checking }
            if userInitiated || now - (firstDeniedAt ?? now) >= 1.25 { state = .unavailable }
        }
        return state
    }
}
