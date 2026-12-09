import Carbon
import Combine

final class PlacementShortcut: ObservableObject {
    static let label = "⌃⌥⌘R"
    private static let identifier = EventHotKeyID(signature: 0x57444546, id: 1)

    @Published private(set) var available = false
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var action: (() -> Void)?

    func start(action: @escaping () -> Void) {
        guard handler == nil else { return }
        self.action = action
        let target = GetApplicationEventTarget()
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard result == noErr, id.signature == PlacementShortcut.identifier.signature, id.id == PlacementShortcut.identifier.id else {
                return OSStatus(eventNotHandledErr)
            }
            let shortcut = Unmanaged<PlacementShortcut>.fromOpaque(context).takeUnretainedValue()
            shortcut.action?()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else { return }
        available = RegisterEventHotKey(UInt32(kVK_ANSI_R), UInt32(controlKey | optionKey | cmdKey),
                                        Self.identifier, target, 0, &registration) == noErr
    }

    deinit {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
    }
}
