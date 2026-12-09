import SwiftUI
import ServiceManagement
import Combine
import Carbon

@main
@MainActor
final class WindowDefaultsApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = WindowRules()
    private let shortcut = PlacementShortcut()
    private let updater = UpdateChecker()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var languageChanges: AnyCancellable?
    private var updateChanges: AnyCancellable?
    private var themeChanges: AnyCancellable?
    private var keyMonitor: Any?
    private var askingToQuit = false

    static func main() {
        let app = NSApplication.shared
        let delegate = WindowDefaultsApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DiagnosticLog.shared.record(.info, .app, "Started Window Defaults \(UpdateChecker.version).")
        SettingsTypeface.register()
        if CommandLine.arguments.contains("--clean-install") { model.setLaunchAtLogin(false) }
        installKeyboardCommands()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Window Defaults")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        shortcut.start { [weak self] in self?.applyLayoutToKeyWindow() }
        languageChanges = model.$language.sink { [weak self] language in
            self?.settingsWindow?.title = language.text("Window Defaults Settings")
        }
        themeChanges = model.$theme.sink { [weak self] theme in
            self?.settingsWindow?.appearance = theme.windowAppearance
        }
        updateChanges = updater.$state.sink { [weak self] state in
            let symbol: String
            if case .available = state { symbol = "arrow.down.circle" } else { symbol = "macwindow" }
            self?.statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Window Defaults")
        }
        if updater.checkAtLaunch { updater.check() }
        if model.showSettingsAtLaunch || model.launchGuide != nil {
            DispatchQueue.main.async { [weak self] in self?.showSettings() }
        }
    }

    private func tr(_ key: String) -> String { model.language.text(key) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addMenuItem(tr("Settings…"), action: #selector(showSettings), to: menu)
        addMenuItem(tr("Check for Updates…"), action: #selector(checkForUpdates), to: menu)
        let automatic = addMenuItem(tr("Apply to New Windows"), action: #selector(toggleAutomatic), to: menu)
        automatic.state = model.enabled ? .on : .off
        if model.permissionState == .unavailable {
            addMenuItem(tr("Recheck Accessibility"), action: #selector(recheckAccessibility), to: menu)
        }
        menu.addItem(.separator())
        addMenuItem(tr("Quit Window Defaults"), action: #selector(quit), key: "q", to: menu)
    }

    @discardableResult
    private func addMenuItem(_ title: String, action: Selector, key: String = "", to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = SettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 590),
                              styleMask: SettingsWindow.styles,
                              backing: .buffered, defer: false)
            window.title = model.language.text("Window Defaults Settings")
            window.isReleasedWhenClosed = false
            window.appearance = model.theme.windowAppearance
            window.contentViewController = NSHostingController(rootView: RuleSettings(model: model, shortcut: shortcut, updater: updater))
            window.setContentSize(NSSize(width: 780, height: 590))
            window.contentMinSize = SettingsWindow.minimumContentSize
            if !window.setFrameUsingName("SettingsWindow") { window.center() }
            window.setFrameAutosaveName("SettingsWindow")
            settingsWindow = window
            if model.applySettingsLayoutAtLaunch { (window as? SettingsWindow)?.apply(model.settingsLayout) }
        }
        model.refreshLoginStatus()
        model.refreshAccessibility()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshAccessibility()
    }

    private func applyLayoutToKeyWindow() {
        if NSApp.isActive, let window = NSApp.keyWindow as? SettingsWindow {
            window.apply(model.settingsLayout)
        } else {
            model.applyToFocusedWindow()
        }
    }

    @objc private func toggleAutomatic() { model.setEnabled(!model.enabled) }
    @objc private func checkForUpdates() {
        model.settingsPage = .general
        showSettings()
        if case .available = updater.state { return }
        updater.check()
    }

    @objc private func recheckAccessibility() {
        model.settingsPage = .general
        showSettings()
        model.recheckAccessibility()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    private func installKeyboardCommands() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command else { return event }
            let character = event.charactersIgnoringModifiers?.lowercased()
            let fallback = character?.unicodeScalars.allSatisfy(\.isASCII) != true
            switch (character, fallback ? event.keyCode : nil) {
            case ("w", _), (_, UInt16(kVK_ANSI_W)):
                guard let window = self.settingsWindow, event.window == window || NSApp.keyWindow == window else { return event }
                window.performClose(nil)
            case ("q", _), (_, UInt16(kVK_ANSI_Q)):
                NSApp.terminate(nil)
            default:
                return event
            }
            return nil
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.confirmQuit else { return .terminateNow }
        guard !askingToQuit else { return .terminateCancel }
        askingToQuit = true
        defer { askingToQuit = false }
        let alert = NSAlert()
        alert.messageText = tr("Quit Window Defaults?")
        alert.informativeText = tr("Quitting pauses automatic window placement.")
        alert.addButton(withTitle: tr("Quit"))
        alert.addButton(withTitle: tr("Cancel")).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        DiagnosticLog.shared.record(.info, .app, "Quit Window Defaults.")
        DiagnosticLog.shared.flushWrites()
        model.flushLayoutChanges()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }
}

final class SettingsWindow: NSWindow {
    static let styles: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
    static let minimumContentSize = NSSize(width: 620, height: 420)
    static var minimumFrameSize: CGSize {
        frameRect(forContentRect: CGRect(origin: .zero, size: minimumContentSize), styleMask: styles).size
    }

    func apply(_ layout: WindowLayout) {
        guard !isMiniaturized, !styleMask.contains(.fullScreen),
              let display = Display.containing(Display.convertWindowCoordinates(frame), in: Display.all) else { return }
        let target = layout.frame(on: display, minimum: Self.minimumFrameSize)
        setFrame(Display.convertWindowCoordinates(target), display: true)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
