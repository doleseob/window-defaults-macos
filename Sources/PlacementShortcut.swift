import Foundation
import Carbon
import Combine

struct ShortcutKeys: Codable, Equatable {
    let code: UInt32
    let modifiers: UInt32
    let key: String

    static let initial = ShortcutKeys(code: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | optionKey | cmdKey), key: "R")

    var label: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + key
    }

    init(code: UInt32, modifiers: UInt32, key: String) {
        self.code = code
        self.modifiers = modifiers
        self.key = key
    }

    struct Key: Identifiable {
        let code: UInt32
        let title: String
        var id: UInt32 { code }
    }

    static let choices: [Key] = [
        (kVK_ANSI_A, "A"), (kVK_ANSI_B, "B"), (kVK_ANSI_C, "C"), (kVK_ANSI_D, "D"),
        (kVK_ANSI_E, "E"), (kVK_ANSI_F, "F"), (kVK_ANSI_G, "G"), (kVK_ANSI_H, "H"),
        (kVK_ANSI_I, "I"), (kVK_ANSI_J, "J"), (kVK_ANSI_K, "K"), (kVK_ANSI_L, "L"),
        (kVK_ANSI_M, "M"), (kVK_ANSI_N, "N"), (kVK_ANSI_O, "O"), (kVK_ANSI_P, "P"),
        (kVK_ANSI_Q, "Q"), (kVK_ANSI_R, "R"), (kVK_ANSI_S, "S"), (kVK_ANSI_T, "T"),
        (kVK_ANSI_U, "U"), (kVK_ANSI_V, "V"), (kVK_ANSI_W, "W"), (kVK_ANSI_X, "X"),
        (kVK_ANSI_Y, "Y"), (kVK_ANSI_Z, "Z"),
        (kVK_ANSI_0, "0"), (kVK_ANSI_1, "1"), (kVK_ANSI_2, "2"), (kVK_ANSI_3, "3"),
        (kVK_ANSI_4, "4"), (kVK_ANSI_5, "5"), (kVK_ANSI_6, "6"), (kVK_ANSI_7, "7"),
        (kVK_ANSI_8, "8"), (kVK_ANSI_9, "9"),
        (kVK_F1, "F1"), (kVK_F2, "F2"), (kVK_F3, "F3"), (kVK_F4, "F4"),
        (kVK_F5, "F5"), (kVK_F6, "F6"), (kVK_F7, "F7"), (kVK_F8, "F8"),
        (kVK_F9, "F9"), (kVK_F10, "F10"), (kVK_F11, "F11"), (kVK_F12, "F12"),
        (kVK_Space, "Space"), (kVK_Tab, "⇥"), (kVK_Return, "↩"), (kVK_Escape, "Esc"),
        (kVK_ANSI_Grave, "`"), (kVK_LeftArrow, "←"), (kVK_RightArrow, "→"),
        (kVK_UpArrow, "↑"), (kVK_DownArrow, "↓")
    ].map { Key(code: UInt32($0.0), title: $0.1) }

    static let modifierChoices: [(mask: UInt32, symbol: String, title: String)] = [
        (UInt32(controlKey), "⌃", "Control"), (UInt32(optionKey), "⌥", "Option"),
        (UInt32(shiftKey), "⇧", "Shift"), (UInt32(cmdKey), "⌘", "Command")
    ]

    var reserved: Bool {
        let command = UInt32(cmdKey), shift = UInt32(shiftKey), option = UInt32(optionKey), control = UInt32(controlKey)
        switch Int(code) {
        case kVK_Tab: return modifiers == command || modifiers == command | shift
        case kVK_Space: return modifiers == command || modifiers == command | option || modifiers == control || modifiers == control | option
        case kVK_ANSI_W, kVK_ANSI_Q, kVK_ANSI_Grave: return modifiers == command || modifiers == command | shift
        case kVK_Escape: return modifiers == command | option
        case kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6:
            return modifiers == command | shift || modifiers == command | shift | control
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow:
            return modifiers == control
        default: return false
        }
    }
}

final class PlacementShortcut: ObservableObject {
    private static let signature: OSType = 0x57444546

    @Published private(set) var available = false
    @Published private(set) var keys: ShortcutKeys
    @Published var isEditing = false
    @Published var draftCode = ShortcutKeys.initial.code
    @Published var draftModifiers = ShortcutKeys.initial.modifiers
    @Published private(set) var warning: String?
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var eventID: UInt32 = 0
    private var action: (() -> Void)?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keys = defaults.data(forKey: "placementShortcut").flatMap {
            try? JSONDecoder().decode(ShortcutKeys.self, from: $0)
        } ?? .initial
    }

    func start(action: @escaping () -> Void) {
        guard handler == nil else { return }
        self.action = action
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            let shortcut = Unmanaged<PlacementShortcut>.fromOpaque(context).takeUnretainedValue()
            guard result == noErr, id.signature == PlacementShortcut.signature, id.id == shortcut.eventID else {
                return OSStatus(eventNotHandledErr)
            }
            shortcut.action?()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else {
            DiagnosticLog.shared.record(.error, .shortcuts, "Could not start the global shortcut handler (\(installed)).")
            return
        }
        _ = change(to: keys)
    }

    @discardableResult
    func change(to candidate: ShortcutKeys) -> Bool {
        guard candidate.modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else {
            warning = "Include Command, Control, or Option in the shortcut."
            return false
        }
        guard !candidate.reserved else {
            warning = "That shortcut is reserved by macOS or Window Defaults."
            return false
        }
        guard handler != nil else {
            warning = "That shortcut is already in use or unavailable."
            return false
        }
        if available, candidate.code == keys.code, candidate.modifiers == keys.modifiers {
            warning = nil
            return true
        }

        let newID = eventID == 1 ? UInt32(2) : UInt32(1)
        var newRegistration: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: Self.signature, id: newID)
        let status = RegisterEventHotKey(candidate.code, candidate.modifiers, identifier,
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &newRegistration)
        guard status == noErr, let newRegistration else {
            warning = "That shortcut is already in use or unavailable."
            DiagnosticLog.shared.record(.warning, .shortcuts, "Could not register the global shortcut (\(status)).")
            return false
        }

        if let registration { UnregisterEventHotKey(registration) }
        registration = newRegistration
        eventID = newID
        available = true
        keys = candidate
        warning = nil
        if let data = try? JSONEncoder().encode(candidate) { defaults.set(data, forKey: "placementShortcut") }
        return true
    }

    func edit() {
        draftCode = keys.code
        draftModifiers = keys.modifiers
        warning = nil
        isEditing = true
    }

    func saveDraft() {
        guard let key = ShortcutKeys.choices.first(where: { $0.code == draftCode }) else { return }
        if change(to: ShortcutKeys(code: key.code, modifiers: draftModifiers, key: key.title)) {
            isEditing = false
        }
    }

    deinit {
        if let registration { UnregisterEventHotKey(registration) }
        if let handler { RemoveEventHandler(handler) }
    }
}
