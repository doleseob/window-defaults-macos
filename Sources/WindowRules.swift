import AppKit
import ApplicationServices
import Combine
import OSLog
import ServiceManagement

struct WindowRule: Identifiable, Codable {
    let id: String
    let name: String
    var placement: WindowPlacement?
    var layout: WindowLayout?
}

enum SettingsPage { case layouts, settings, general }

struct BatchApplication {
    var applied = 0
    var unmatched = 0
    var appsWithoutWindows = 0
}

final class WindowRules: ObservableObject {
    @Published private(set) var rules: [WindowRule]
    @Published private(set) var permissionState: AccessibilityStatus.State = .checking
    var hasPermission: Bool { permissionState == .granted }
    @Published private(set) var enabled: Bool
    @Published private(set) var messages: [String: String] = [:]
    @Published private(set) var measurements: [String: WindowMeasurement] = [:]
    @Published private(set) var defaultLayout: WindowLayout
    @Published private(set) var settingsLayout: WindowLayout
    @Published private(set) var applySettingsLayoutAtLaunch: Bool
    @Published private(set) var theme: SettingsTheme
    @Published private(set) var language: AppLanguage
    @Published private(set) var showSettingsAtLaunch: Bool
    @Published private(set) var confirmQuit: Bool
    @Published var settingsPage: SettingsPage = .layouts
    @Published private(set) var launchGuide: LaunchGuide?
    @Published private(set) var batchResult: BatchApplication?
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published private(set) var loginMessage: String?
    @Published var selection: Set<String> = []

    private struct ProcessWindows {
        let bundleID: String
        let app: AXUIElement
        let observer: WindowObserver
        var known: [AXUIElement] = []
        var pending: [PendingWindow] = []
        var seedExistingWindows: Bool

        mutating func finish(_ window: AXUIElement) {
            pending.removeAll { CFEqual($0.element, window) }
            if !known.contains(where: { CFEqual($0, window) }) { known.append(window) }
        }

        mutating func discover(_ window: AXUIElement, at time: TimeInterval) {
            guard !known.contains(where: { CFEqual($0, window) }),
                  !pending.contains(where: { CFEqual($0.element, window) }) else { return }
            pending.append(PendingWindow(element: window, readiness: WindowReadiness(at: time)))
        }
    }

    private struct PendingWindow {
        let element: AXUIElement
        var readiness: WindowReadiness
    }

    private let workspace = NSWorkspace.shared
    private let defaults: UserDefaults
    private let permissionCheck: () -> Bool
    private var accessibility = AccessibilityStatus()
    private let accessibilityLog = Logger(subsystem: "local.windowdefaults.app", category: "Accessibility")
    private var processes: [pid_t: ProcessWindows] = [:]
    private var timer: Timer?
    private enum LayoutPreference: Hashable { case settings, defaults, rules }
    private var pendingLayoutPreferences: Set<LayoutPreference> = []
    private var layoutSave: DispatchWorkItem?

    init(defaults: UserDefaults = .standard, version: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
         arguments: [String] = CommandLine.arguments, permissionCheck: @escaping () -> Bool = { AXIsProcessTrustedWithOptions(nil) }) {
        self.defaults = defaults
        self.permissionCheck = permissionCheck
        let pendingGuide = LaunchGuide.pending(version: version, acknowledged: defaults.string(forKey: "acknowledgedLaunchGuideVersion"),
                                               hasPreviousInstall: defaults.bool(forKey: "didMigratePointLayouts"), arguments: arguments,
                                               saved: defaults.string(forKey: "pendingLaunchGuide"))
        launchGuide = pendingGuide
        defaults.set(pendingGuide?.id, forKey: "pendingLaunchGuide")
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
        settingsLayout = defaults.data(forKey: "settingsWindowLayout").flatMap {
            try? decoder.decode(WindowLayout.self, from: $0)
        } ?? .settingsDefault
        applySettingsLayoutAtLaunch = defaults.object(forKey: "applySettingsLayoutAtLaunch") == nil
            || defaults.bool(forKey: "applySettingsLayoutAtLaunch")
        theme = defaults.string(forKey: "settingsTheme").flatMap(SettingsTheme.init(rawValue:)) ?? .system
        enabled = defaults.object(forKey: "automaticPlacement") as? Bool ?? true
        language = defaults.string(forKey: "appLanguage").flatMap(AppLanguage.init(rawValue:)) ?? .english
        showSettingsAtLaunch = defaults.object(forKey: "showSettingsAtLaunch") == nil
            || defaults.bool(forKey: "showSettingsAtLaunch")
        confirmQuit = defaults.object(forKey: "confirmQuit") == nil || defaults.bool(forKey: "confirmQuit")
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
        let timer = Timer(timeInterval: 0.33, repeats: true) { [weak self] _ in
            self?.watch()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
        layoutSave?.cancel()
    }

    func openAccessibilitySettings() {
        if recheckAccessibility() { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            workspace.open(url)
        }
    }

    @discardableResult
    func recheckAccessibility() -> Bool {
        watch(userInitiated: true)
        return hasPermission
    }

    func refreshAccessibility() { watch() }

    func dismissLaunchGuide() {
        guard let guide = launchGuide else { return }
        defaults.set(guide.version, forKey: "acknowledgedLaunchGuideVersion")
        defaults.removeObject(forKey: "pendingLaunchGuide")
        launchGuide = nil
    }

    func showReleaseNotes() {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { return }
        launchGuide = LaunchGuide(version: version, kind: .update)
    }

    func previewDisplay(for appID: String?, from settingsFrame: CGRect?) -> Display? {
        let displays = Display.all
        if let appID, permissionCheck() {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: appID) where !app.isHidden {
                if let window = AccessibleWindow.preferredWindow(of: accessibilityApp(app)),
                   let frame = AccessibleWindow.frame(of: window),
                   let display = Display.containing(frame, in: displays) {
                    return display
                }
            }
        }
        if let settingsFrame {
            return Display.containing(Display.convertWindowCoordinates(settingsFrame), in: displays)
        }
        return displays.first
    }

    func setTheme(_ theme: SettingsTheme) {
        self.theme = theme
        defaults.set(theme.rawValue, forKey: "settingsTheme")
    }

    func setSettingsLayout(_ layout: WindowLayout) {
        guard settingsLayout != layout else { return }
        settingsLayout = layout
        scheduleLayoutSave(.settings)
    }

    func setApplySettingsLayoutAtLaunch(_ value: Bool) {
        applySettingsLayoutAtLaunch = value
        defaults.set(value, forKey: "applySettingsLayoutAtLaunch")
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

    func setConfirmQuit(_ value: Bool) {
        confirmQuit = value
        defaults.set(value, forKey: "confirmQuit")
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
            DiagnosticLog.shared.record(.warning, .login, "Could not change the login setting.")
        }
    }

    func setDefaultLayout(_ layout: WindowLayout) {
        guard defaultLayout != layout else { return }
        defaultLayout = layout
        for rule in rules where rule.layout == nil && rule.placement == nil { clearResult(rule.id) }
        scheduleLayoutSave(.defaults)
    }

    func setLayout(_ layout: WindowLayout?, for id: String) {
        guard let index = rules.firstIndex(where: { $0.id == id }),
              rules[index].placement != nil || rules[index].layout != layout else { return }
        var rule = rules[index]
        rule.placement = nil
        rule.layout = layout
        rules[index] = rule
        clearResult(id)
        scheduleLayoutSave(.rules)
    }

    private func scheduleLayoutSave(_ preference: LayoutPreference) {
        pendingLayoutPreferences.insert(preference)
        layoutSave?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.flushLayoutChanges() }
        layoutSave = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: task)
    }

    func flushLayoutChanges() {
        layoutSave?.cancel()
        layoutSave = nil
        let encoder = JSONEncoder()
        for preference in pendingLayoutPreferences {
            switch preference {
            case .settings:
                if let data = try? encoder.encode(settingsLayout) { defaults.set(data, forKey: "settingsWindowLayout") }
            case .defaults:
                if let data = try? encoder.encode(defaultLayout) { defaults.set(data, forKey: "defaultLayout") }
            case .rules:
                persist()
            }
        }
        pendingLayoutPreferences.removeAll()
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
        selection.remove(id)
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
        finishPending(window)
        apply(rule, to: window)
    }

    func applyToApps(_ ids: Set<String>) {
        guard permissionCheck(), !ids.isEmpty else { return }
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
                finishPending(window)
                if apply(rule, to: window) { result.applied += 1 }
                else { result.unmatched += 1 }
            }
        }
        batchResult = result
    }

    private func finishPending(_ window: AXUIElement) {
        var pid: pid_t = 0
        if AXUIElementGetPid(window, &pid) == .success { processes[pid]?.finish(window) }
    }

    func applyToFocusedWindow() {
        guard permissionCheck(), let app = workspace.frontmostApplication,
              let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
              let window = AccessibleWindow.focusedWindow(of: accessibilityApp(app)) else { return }
        if let rule = rules.first(where: { $0.id == id }) {
            processes[app.processIdentifier]?.finish(window)
            apply(rule, to: window)
        } else {
            apply(WindowRule(id: id, name: app.localizedName ?? id), to: window, report: false)
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(rules) { defaults.set(data, forKey: "windowRules") }
    }

    private func clearResult(_ id: String) {
        if messages[id] != nil { messages[id] = nil }
        if measurements[id] != nil { measurements[id] = nil }
    }

    private func openWindow(for id: String) -> AXUIElement? {
        clearResult(id)
        guard permissionCheck() else {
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

    private func watch(seedExistingWindows: Bool = false, userInitiated: Bool = false) {
        let trusted = permissionCheck()
        let permissionJustGranted = trusted && !hasPermission
        let status = accessibility.update(trusted: trusted, now: ProcessInfo.processInfo.systemUptime,
                                          userInitiated: userInitiated)
        if permissionState != status {
            permissionState = status
            accessibilityLog.info("Running copy Accessibility status: \(String(describing: status), privacy: .public)")
            switch status {
            case .granted: DiagnosticLog.shared.record(.info, .accessibility, "Allowed")
            case .unavailable: DiagnosticLog.shared.record(.warning, .accessibility, "Access Unconfirmed")
            case .checking: break
            }
        }
        guard trusted, enabled, !rules.isEmpty else {
            processes.removeAll()
            return
        }

        let ruleByID = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        let running = workspace.runningApplications.filter { $0.bundleIdentifier.flatMap { ruleByID[$0] } != nil }
        let activePIDs = Set(running.map(\.processIdentifier))
        processes = processes.filter { activePIDs.contains($0.key) }
        let now = ProcessInfo.processInfo.systemUptime
        for application in running {
            guard let id = application.bundleIdentifier, let rule = ruleByID[id] else { continue }
            let pid = application.processIdentifier
            var process = processes[pid] ?? observe(application, id: id, seedExisting: seedExistingWindows || permissionJustGranted)
            defer { processes[pid] = process }
            guard !application.isHidden else { continue }
            let windows = AccessibleWindow.windows(of: process.app)
            let focused = AccessibleWindow.focusedWindow(of: process.app)
            if process.seedExistingWindows {
                guard let windows else { continue }
                process.known = windows
                if let focused { process.finish(focused) }
                process.seedExistingWindows = false
                continue
            }
            process.known.removeAll { known in
                windows.map { listed in !listed.contains(where: { CFEqual($0, known) }) } == true
                    && AccessibleWindow.isDestroyed(known)
            }
            for window in windows ?? [] { process.discover(window, at: now) }
            if let focused { process.discover(focused, at: now) }
            settlePending(&process, rule: rule, at: now)
        }
    }

    private func observe(_ running: NSRunningApplication, id: String, seedExisting: Bool) -> ProcessWindows {
        let app = accessibilityApp(running)
        let pid = running.processIdentifier
        let observer = WindowObserver(pid: pid, app: app) { [weak self] created in
            guard let self, var process = self.processes[pid] else { return }
            if let created, !process.seedExistingWindows {
                process.discover(created, at: ProcessInfo.processInfo.systemUptime)
                self.processes[pid] = process
            }
            self.watch()
        }
        return ProcessWindows(bundleID: id, app: app, observer: observer, seedExistingWindows: seedExisting)
    }

    private func settlePending(_ process: inout ProcessWindows, rule: WindowRule, at time: TimeInterval) {
        var finished: [AXUIElement] = []
        for index in process.pending.indices {
            let window = process.pending[index].element
            if AccessibleWindow.isDestroyed(window) {
                finished.append(window)
                continue
            }
            let frame = AccessibleWindow.isStandard(window) && AccessibleWindow.isAvailable(window)
                ? AccessibleWindow.frame(of: window) : nil
            switch process.pending[index].readiness.next(frame: frame, at: time) {
            case .wait:
                continue
            case .finish:
                finished.append(window)
            case .apply:
                guard let frame else { continue }
                let applied = apply(rule, to: window)
                if process.pending[index].readiness.attempted(from: frame, at: time, changed: applied) {
                    finished.append(window)
                }
            }
        }
        for window in finished { process.finish(window) }
    }

    @discardableResult
    private func apply(_ rule: WindowRule, to window: AXUIElement, report: Bool = true) -> Bool {
        if report { clearResult(rule.id) }
        let displays = Display.all
        guard let current = AccessibleWindow.frame(of: window),
              let display = rule.placement.flatMap({ placement in displays.first { $0.id == placement.displayID } })
                ?? Display.containing(current, in: displays) else {
            placementWarning("Could not read the window size or position.", id: rule.id, show: report)
            return false
        }
        let layout = rule.layout ?? defaultLayout
        let requested = rule.placement.map { CGSize(width: $0.width, height: $0.height) }
            ?? layout.requestedSize(on: display)
        let target = rule.placement?.frame(on: display) ?? layout.frame(on: display)
        guard let actual = AccessibleWindow.apply(target, to: window) else {
            placementWarning("Could not verify the window size or position.", id: rule.id, show: report)
            return false
        }
        let matches = AccessibleWindow.matches(target, actual)
        if !matches {
            placementWarning("This window did not match the requested size or position.", id: rule.id, show: report)
        }
        guard report else { return matches }
        measurements[rule.id] = WindowMeasurement(size: actual.size)
        guard matches else { return false }
        if requested.width > display.visible.width || requested.height > display.visible.height {
            messages[rule.id] = "Fit the window to the available screen area."
        } else {
            messages[rule.id] = "Applied the layout."
        }
        return true
    }

    private func placementWarning(_ message: String, id: String, show: Bool) {
        if show { messages[id] = message }
        DiagnosticLog.shared.record(.warning, .placement, message)
    }
}
