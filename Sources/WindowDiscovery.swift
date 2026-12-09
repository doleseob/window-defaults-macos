import ApplicationServices
import Foundation

/// A window can appear in AXWindows before its initial geometry is usable.
struct WindowReadiness {
    private let firstSeen: TimeInterval
    private var sampledFrame: CGRect?
    private var stableSince: TimeInterval = 0
    private var lastAttempt: TimeInterval?
    private var originalFrame: CGRect?
    private var confirmedAt: TimeInterval?

    enum Decision: Equatable { case wait, apply, finish }

    init(at time: TimeInterval) { firstSeen = time }

    mutating func next(frame: CGRect?, at time: TimeInterval) -> Decision {
        if let confirmedAt {
            guard time - confirmedAt >= 0.22 else { return .wait }
            // Some apps restore their initial frame just after accepting the AX write.
            if time - confirmedAt <= 0.75, let frame, frame == originalFrame {
                return .apply
            }
            return .finish
        }
        if time - firstSeen > 5 { return .finish }
        guard let frame else { return .wait }
        if sampledFrame != frame {
            sampledFrame = frame
            stableSince = time
            return .wait
        }
        guard time - stableSince >= 0.22,
              lastAttempt.map({ time - $0 >= 0.35 }) ?? true else { return .wait }
        return .apply
    }

    mutating func attempted(from frame: CGRect, at time: TimeInterval, changed: Bool) -> Bool {
        lastAttempt = time
        guard changed else { return confirmedAt != nil }
        if confirmedAt != nil { return true }
        originalFrame = frame
        confirmedAt = time
        return false
    }
}

final class WindowObserver {
    private var observer: AXObserver?
    private let callback: (AXUIElement?) -> Void

    init(pid: pid_t, app: AXUIElement, callback: @escaping (AXUIElement?) -> Void) {
        self.callback = callback
        var observer: AXObserver?
        let result = AXObserverCreate(pid, { _, element, notification, context in
            guard let context else { return }
            let listener = Unmanaged<WindowObserver>.fromOpaque(context).takeUnretainedValue()
            let created = notification as String == kAXWindowCreatedNotification
            let window = created ? element : nil
            DispatchQueue.main.async { [weak listener] in listener?.callback(window) }
        }, &observer)
        guard result == .success, let observer else { return }
        self.observer = observer
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        for notification in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification] {
            AXObserverAddNotification(observer, app, notification as CFString, pointer)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    deinit {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
    }
}
