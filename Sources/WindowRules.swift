import AppKit
import ApplicationServices
import Combine
import ServiceManagement

struct WindowRule: Identifiable, Codable {
    let id: String
    let name: String
    var placement: WindowPlacement?
    var layout: WindowLayout?
}

struct BatchApplication {
    var applied = 0
    var unmatched = 0
    var appsWithoutWindows = 0
}

final class WindowRules: ObservableObject {
    @Published private(set) var rules: [WindowRule]
    @Published private(set) var hasPermission = AXIsProcessTrusted()
    @Published private(set) var enabled: Bool
    @Published private(set) var messages: [String: String] = [:]
    @Published private(set) var measurements: [String: WindowMeasurement] = [:]
    @Published private(set) var defaultLayout: WindowLayout
    @Published private(set) var language: AppLanguage
    @Published private(set) var showSettingsAtLaunch: Bool
    @Published private(set) var batchResult: BatchApplication?
    @Published var selectAppsForBatch = false
    @Published var batchSelection: Set<String> = []
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published private(set) var loginMessage: String?
    @Published var selection: String?

    private struct ProcessWindows {
        let bundleID: String
        let app: AXUIElement
        var known: [AXUIElement] = []
        var seedExistingWindows: Bool
    }

    private let workspace = NSWorkspace.shared
    private let defaults: UserDefaults
    private var processes: [pid_t: ProcessWindows] = [:]
    private var timer: Timer?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        decoder.userInfo[WindowLayout.previousDisplayScale] = Double(NSScreen.screens.first?.backingScaleFactor ?? 1)
        let savedRules = defaults.data(forKey: "windowRules").flatMap {
            try? decoder.decode([WindowRule].self, from: $0)
        }
        let savedLayout = defaults.data(forKey: "defaultLayout").flatMap {
            try? decoder.decode(WindowLayout.self, from: $0)
        }
        rules = savedRules ?? []
        defaultLayout = savedLayout ?? WindowLayout()
        enabled = defaults.object(forKey: "automaticPlacement") as? Bool ?? true
        language = defaults.string(forKey: "appLanguage").flatMap(AppLanguage.init(rawValue:)) ?? .english
        showSettingsAtLaunch = defaults.object(forKey: "showSettingsAtLaunch") == nil
            || defaults.bool(forKey: "showSettingsAtLaunch")
        selection = ""
        if !defaults.bool(forKey: "didMigratePointLayouts") {
            if let savedRules, let data = try? JSONEncoder().encode(savedRules) {
                defaults.set(data, forKey: "windowRules")
            }
            if let savedLayout, let data = try? JSONEncoder().encode(savedLayout) {
                defaults.set(data, forKey: "defaultLayout")
            }
            defaults.set(true, forKey: "didMigratePointLayouts")
        }
        watch(seedExistingWindows: true)
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.watch()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit { timer?.invalidate() }

    func requestPermission() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            workspace.open(url)
        }
    }

    func setEnabled(_ value: Bool) {
        enabled = value
        defaults.set(value, forKey: "automaticPlacement")
        processes.removeAll()
        if value { watch(seedExistingWindows: true) }
    }

    func refreshLoginStatus() { loginStatus = SMAppService.mainApp.status }

    func setLanguage(_ value: AppLanguage) {
        language = value
        defaults.set(value.rawValue, forKey: "appLanguage")
    }

    func setShowSettingsAtLaunch(_ value: Bool) {
        showSettingsAtLaunch = value
        defaults.set(value, forKey: "showSettingsAtLaunch")
    }

    func setLaunchAtLogin(_ value: Bool) {
        defer { refreshLoginStatus() }
        loginMessage = nil
        let service = SMAppService.mainApp
        do {
            if value, service.status != .enabled {
                try service.register()
            } else if !value, service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            loginMessage = error.localizedDescription
        }
    }

    func setDefaultLayout(_ layout: WindowLayout) {
        defaultLayout = layout
        for rule in rules where rule.layout == nil && rule.placement == nil { clearResult(rule.id) }
        if let data = try? JSONEncoder().encode(layout) { defaults.set(data, forKey: "defaultLayout") }
    }

    func setLayout(_ layout: WindowLayout?, for id: String) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[index].placement = nil
        rules[index].layout = layout
        clearResult(id)
        persist()
    }

    func addApp() -> String? {
        let panel = NSOpenPanel()
        panel.title = language.text("Choose an App to Arrange")
        panel.prompt = language.text("Add App")
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url),
              let id = bundle.bundleIdentifier, id != Bundle.main.bundleIdentifier else { return nil }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        add(id: id, name: name)
        return id
    }

    var runningApps: [NSRunningApplication] {
        workspace.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil &&
                $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
    }

    func add(id: String, name: String) {
        guard !rules.contains(where: { $0.id == id }) else { return }
        rules.append(WindowRule(id: id, name: name))
        persist()
        watch(seedExistingWindows: true)
    }

    func remove(_ id: String) {
        rules.removeAll { $0.id == id }
        clearResult(id)
        processes = processes.filter { $0.value.bundleID != id }
        persist()
    }

    func capture(_ id: String) {
        guard let index = rules.firstIndex(where: { $0.id == id }),
              let window = openWindow(for: id) else { return }
        guard let frame = AccessibleWindow.frame(of: window),
              let display = Display.containing(frame, in: Display.all) else {
            messages[id] = "Could not read the window size or position."
            return
        }
        rules[index].placement = WindowPlacement(frame: frame, display: display)
        rules[index].layout = nil
        messages[id] = "Saved the current window layout."
        measurements[id] = WindowMeasurement(size: frame.size)
        persist()
    }

    func applyNow(_ id: String) {
        guard let rule = rules.first(where: { $0.id == id }),
              let window = openWindow(for: id) else { return }
        apply(rule, to: window)
    }

    func chooseBatchApps() {
        batchSelection = Set(selection.flatMap { $0.isEmpty ? nil : [$0] } ?? [])
        selectAppsForBatch = true
    }

    func applyToApps(_ ids: Set<String>) {
        guard AXIsProcessTrusted(), !ids.isEmpty else { return }
        var result = BatchApplication()
        for rule in rules where ids.contains(rule.id) {
            let windows = NSRunningApplication.runningApplications(withBundleIdentifier: rule.id)
                .filter { !$0.isHidden }
                .flatMap { AccessibleWindow.windows(of: accessibilityApp($0)) ?? [] }
                .filter { AccessibleWindow.isStandard($0) && AccessibleWindow.isAvailable($0) }
            if windows.isEmpty {
                clearResult(rule.id)
                messages[rule.id] = "Open a standard window in this app."
                result.appsWithoutWindows += 1
            }
            for window in windows {
                if apply(rule, to: window) { result.applied += 1 }
                else { result.unmatched += 1 }
            }
        }
        batchResult = result
    }

    func applyToFocusedWindow() {
        guard AXIsProcessTrusted(), let app = workspace.frontmostApplication,
              let rule = rules.first(where: { $0.id == app.bundleIdentifier }),
              let window = AccessibleWindow.focusedWindow(of: accessibilityApp(app)) else { return }
        let pid = app.processIdentifier
        var process = processes[pid] ?? ProcessWindows(
            bundleID: rule.id, app: accessibilityApp(app), seedExistingWindows: false
        )
        if !process.known.contains(where: { CFEqual($0, window) }) {
            process.known.append(window)
            if enabled { processes[pid] = process }
        }
        apply(rule, to: window)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(rules) { defaults.set(data, forKey: "windowRules") }
    }

    private func clearResult(_ id: String) {
        messages[id] = nil
        measurements[id] = nil
    }

    private func openWindow(for id: String) -> AXUIElement? {
        clearResult(id)
        guard AXIsProcessTrusted() else {
            messages[id] = "Allow Accessibility access first."
            return nil
        }
        for running in NSRunningApplication.runningApplications(withBundleIdentifier: id) where !running.isHidden {
            if let window = AccessibleWindow.preferredWindow(of: accessibilityApp(running)) { return window }
        }
        messages[id] = "Open a standard window in this app."
        return nil
    }

    private func accessibilityApp(_ running: NSRunningApplication) -> AXUIElement {
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.15)
        return app
    }

    private func watch(seedExistingWindows: Bool = false) {
        let trusted = AXIsProcessTrusted()
        let permissionJustGranted = trusted && !hasPermission
        if hasPermission != trusted { hasPermission = trusted }
        guard trusted, enabled, !rules.isEmpty else {
            processes.removeAll()
            return
        }

        let ruleByID = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        let running = workspace.runningApplications.filter { $0.bundleIdentifier.flatMap { ruleByID[$0] } != nil }
        let activePIDs = Set(running.map(\.processIdentifier))
        processes = processes.filter { activePIDs.contains($0.key) }
        for application in running {
            guard let id = application.bundleIdentifier, let rule = ruleByID[id] else { continue }
            let pid = application.processIdentifier
            var process = processes[pid] ?? ProcessWindows(
                bundleID: id, app: accessibilityApp(application),
                seedExistingWindows: seedExistingWindows || permissionJustGranted
            )
            defer { processes[pid] = process }
            guard !application.isHidden, let windows = AccessibleWindow.windows(of: process.app) else { continue }
            if process.seedExistingWindows {
                process.known = windows
                process.seedExistingWindows = false
                continue
            }
            process.known.removeAll { known in
                !windows.contains(where: { CFEqual($0, known) }) && AccessibleWindow.isDestroyed(known)
            }
            for window in windows where !process.known.contains(where: { CFEqual($0, window) }) {
                guard AccessibleWindow.isStandard(window), AccessibleWindow.frame(of: window) != nil else { continue }
                process.known.append(window)
                if AccessibleWindow.isAvailable(window) { apply(rule, to: window) }
            }
        }
    }

    @discardableResult
    private func apply(_ rule: WindowRule, to window: AXUIElement) -> Bool {
        clearResult(rule.id)
        let displays = Display.all
        guard let current = AccessibleWindow.frame(of: window),
              let display = rule.placement.flatMap({ placement in displays.first { $0.id == placement.displayID } })
                ?? Display.containing(current, in: displays) else {
            messages[rule.id] = "Could not read the window size or position."
            return false
        }
        let layout = rule.layout ?? defaultLayout
        let requested = rule.placement.map { CGSize(width: $0.width, height: $0.height) }
            ?? layout.requestedSize(on: display)
        let target = rule.placement?.frame(on: display) ?? layout.frame(on: display)
        guard let actual = AccessibleWindow.apply(target, to: window) else {
            messages[rule.id] = "Could not verify the window size or position."
            return false
        }
        measurements[rule.id] = WindowMeasurement(size: actual.size)
        if !AccessibleWindow.matches(target, actual) {
            messages[rule.id] = "This window did not match the requested size or position."
            return false
        } else if requested.width > display.visible.width || requested.height > display.visible.height {
            messages[rule.id] = "Fit the window to the available screen area."
        } else {
            messages[rule.id] = "Applied the layout."
        }
        return true
    }
}
