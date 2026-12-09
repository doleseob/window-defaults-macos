import SwiftUI
import ServiceManagement
import Combine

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

    static func main() {
        let app = NSApplication.shared
        let delegate = WindowDefaultsApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Window Defaults")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        shortcut.start { [weak self] in self?.model.applyToFocusedWindow() }
        languageChanges = model.$language.sink { [weak self] language in
            self?.settingsWindow?.title = language.text("Window Defaults Settings")
        }
        updateChanges = updater.$state.sink { [weak self] state in
            let symbol: String
            if case .available = state { symbol = "arrow.down.circle" } else { symbol = "macwindow" }
            self?.statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Window Defaults")
        }
        if updater.checkAtLaunch { updater.check() }
        if model.showSettingsAtLaunch {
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
        if !model.hasPermission {
            addMenuItem(tr("Open Accessibility Settings"), action: #selector(requestPermission), to: menu)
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
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
            window.title = model.language.text("Window Defaults Settings")
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: RuleSettings(model: model, shortcut: shortcut, updater: updater))
            window.setContentSize(NSSize(width: 780, height: 590))
            window.contentMinSize = NSSize(width: 710, height: 540)
            window.center()
            settingsWindow = window
        }
        model.refreshLoginStatus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleAutomatic() { model.setEnabled(!model.enabled) }
    @objc private func checkForUpdates() {
        showSettings()
        if case .available = updater.state { return }
        updater.check()
    }

    @objc private func requestPermission() { model.requestPermission() }
    @objc private func quit() { NSApp.terminate(nil) }
}

final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct RuleSettings: View {
    @ObservedObject var model: WindowRules
    @ObservedObject var shortcut: PlacementShortcut
    @ObservedObject var updater: UpdateChecker

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Toggle(tr("Launch at Login"), isOn: Binding(
                    get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                    set: { model.setLaunchAtLogin($0) }
                ))
                Toggle(tr("Show Settings at Launch"), isOn: Binding(
                    get: { model.showSettingsAtLaunch },
                    set: { model.setShowSettingsAtLaunch($0) }
                ))
                Spacer()
                Picker(tr("Language"), selection: Binding(
                    get: { model.language }, set: { model.setLanguage($0) }
                )) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.name).tag(language)
                    }
                }
                .fixedSize()
            }
            HStack {
                Label(tr("Apply Layout to Active Window"), systemImage: "keyboard")
                Text(shortcut.keys.label).font(.system(.body, design: .monospaced))
                Button(tr("Change Shortcut…")) { shortcut.edit() }
                    .popover(isPresented: $shortcut.isEditing, arrowEdge: .bottom) {
                        ShortcutSettings(shortcut: shortcut, language: model.language)
                    }
            }
            if model.loginStatus == .requiresApproval {
                HStack {
                    Text(tr("Allow Window Defaults in Login Items in System Settings."))
                    Spacer()
                    Button(tr("Open Login Items")) { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            if let loginMessage = model.loginMessage {
                Text(model.language.format("Could not change the login setting. %@", loginMessage))
                    .foregroundStyle(.secondary)
            }
            if !shortcut.available, !shortcut.isEditing {
                Text(tr(shortcut.warning ?? "That shortcut is already in use or unavailable."))
                    .foregroundStyle(.secondary)
            }
            if !model.hasPermission {
                HStack(spacing: 12) {
                    Label(tr("Allow Accessibility access to move and resize windows."), systemImage: "accessibility")
                    Spacer()
                    Button(tr("Open Accessibility Settings")) { model.requestPermission() }
                }
                .padding(12)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
            Divider()
            HSplitView {
                VStack(alignment: .leading, spacing: 8) {
                    List(selection: $model.selection) {
                        Label(tr("Defaults"), systemImage: "slider.horizontal.3").tag("")
                        Section(tr("Configured Apps")) {
                            ForEach(model.rules) { rule in
                                Label(rule.name, systemImage: "app").tag(rule.id)
                            }
                        }
                    }
                    HStack {
                        Menu {
                            Button(tr("Choose from Applications…")) {
                                if let id = model.addApp() { model.selection = id }
                            }
                            let running = model.runningApps
                            if !running.isEmpty {
                                Divider()
                                ForEach(running, id: \.processIdentifier) { app in
                                    if let id = app.bundleIdentifier {
                                        Button(app.localizedName ?? id) {
                                            model.add(id: id, name: app.localizedName ?? id)
                                            model.selection = id
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label(tr("Add App"), systemImage: "plus")
                        }
                        if let selection = model.selection, !selection.isEmpty {
                            Button {
                                model.remove(selection)
                                model.selection = ""
                            } label: {
                                Image(systemName: "minus").accessibilityLabel(tr("Remove Selected App"))
                            }
                            .help(tr("Remove Selected App"))
                        }
                    }
                    .padding(.leading, 8)
                    Menu(tr("Apply Layouts")) {
                        Button(tr("Apply to All Apps")) {
                            NSApp.keyWindow?.makeFirstResponder(nil)
                            model.applyToApps(Set(model.rules.map(\.id)))
                        }
                        Button(tr("Apply to Selected Apps…")) { model.chooseBatchApps() }
                    }
                    .disabled(!model.hasPermission || model.rules.isEmpty)
                    .padding(.leading, 8)
                }
                .frame(minWidth: 195, idealWidth: 210, maxWidth: 280, maxHeight: .infinity)

                ScrollView {
                    Group {
                        if let rule = model.rules.first(where: { $0.id == model.selection }) {
                            ruleDetails(rule)
                        } else {
                            defaultDetails
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(20)
                }
                .frame(minWidth: 390)
            }
            if let result = model.batchResult {
                Text(model.language.format("Windows arranged: %d · Unmatched: %d · Apps without windows: %d",
                                           result.applied, result.unmatched, result.appsWithoutWindows))
                    .foregroundStyle(.secondary)
            }
            Divider()
            UpdateSettings(updater: updater, language: model.language)
        }
        .padding(16)
        .environment(\.locale, model.language.locale)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
        .sheet(isPresented: $model.selectAppsForBatch) { BatchAppPicker(model: model) }
    }

    private func tr(_ key: String) -> String { model.language.text(key) }

    private var defaultDetails: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Defaults")).font(.title2.weight(.semibold))
            Text(tr("Used by new rules and apps set to Use Defaults."))
                .foregroundStyle(.secondary)
            layoutEditor(Binding(get: { model.defaultLayout }, set: { model.setDefaultLayout($0) }))
            Button(tr("Restore Defaults")) { model.setDefaultLayout(WindowLayout()) }
        }
    }

    private func ruleDetails(_ rule: WindowRule) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(rule.name).font(.title2.weight(.semibold))
            Picker(tr("Layout"), selection: Binding(
                get: { rule.placement != nil ? RuleMode.captured : rule.layout != nil ? .custom : .inherited },
                set: { mode in
                    switch mode {
                    case .inherited: model.setLayout(nil, for: rule.id)
                    case .custom: model.setLayout(rule.layout ?? model.defaultLayout, for: rule.id)
                    case .captured: model.capture(rule.id)
                    }
                }
            )) {
                Text(tr("Use Defaults")).tag(RuleMode.inherited)
                Text(tr("Custom Layout")).tag(RuleMode.custom)
                if rule.placement != nil { Text(tr("Captured Layout")).tag(RuleMode.captured) }
            }

            if rule.layout != nil {
                layoutEditor(Binding(
                    get: { model.rules.first(where: { $0.id == rule.id })?.layout ?? model.defaultLayout },
                    set: { model.setLayout($0, for: rule.id) }
                ))
            } else if let placement = rule.placement {
                Text(model.language.format("Captured size: %@ × %@ pt · Offset: %@, %@ pt",
                                           decimal(placement.width), decimal(placement.height),
                                           decimal(placement.x), decimal(placement.y)))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button(tr("Capture Current Window")) { model.capture(rule.id) }
                Button(tr("Apply Now")) {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    model.applyNow(rule.id)
                }
            }
            .disabled(!model.hasPermission)
            if let message = model.messages[rule.id] { Text(tr(message)).foregroundStyle(.secondary) }
            if let measurement = model.measurements[rule.id] {
                Text(measurement.description(in: model.language))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func layoutEditor(_ layout: Binding<WindowLayout>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(tr("Window Size"), selection: layout.sizeMode) {
                Text(tr("Screen Percentage")).tag(WindowLayout.SizeMode.proportional)
                Text(tr("Points (pt)")).tag(WindowLayout.SizeMode.points)
            }
            switch layout.wrappedValue.sizeMode {
            case .proportional:
                dimensions("%", width: layout.widthPercent, height: layout.heightPercent,
                           format: .number.precision(.fractionLength(0...1)).locale(model.language.locale))
                Text(tr("Enter the width and height as percentages of the full display, from 1 to 100."))
                    .foregroundStyle(.secondary)
            case .points:
                dimensions("pt", width: layout.pointWidth, height: layout.pointHeight,
                           format: .number.precision(.fractionLength(0...2)).locale(model.language.locale))
                Text(tr("Points are the units macOS uses for window size."))
                    .foregroundStyle(.secondary)
            }
            Picker(tr("Screen Anchor"), selection: layout.anchor) {
                ForEach(WindowAnchor.allCases) { anchor in Text(tr(anchor.title)).tag(anchor) }
            }
            Text(tr("Anchors use the available area beside the menu bar and Dock."))
                .foregroundStyle(.secondary)
        }
    }

    private func dimensions<Value, Format>(_ unit: String, width: Binding<Value>, height: Binding<Value>,
                                           format: Format) -> some View
    where Format: ParseableFormatStyle, Format.FormatInput == Value, Format.FormatOutput == String {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            LabeledContent(tr("Width")) {
                TextField(tr("Width"), value: width, format: format).labelsHidden()
            }
            LabeledContent(tr("Height")) {
                TextField(tr("Height"), value: height, format: format).labelsHidden()
            }
            Text(unit).foregroundStyle(.secondary)
        }
        .textFieldStyle(.roundedBorder)
        .frame(maxWidth: 340)
        .help(tr("Press Return to save the value."))
    }

    private func decimal(_ value: CGFloat) -> String {
        Double(value).formatted(.number.precision(.fractionLength(0...1)).locale(model.language.locale))
    }

    private enum RuleMode: Hashable { case inherited, custom, captured }
}
