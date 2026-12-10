import ServiceManagement
import SwiftUI

struct RuleSettings: View {
    @ObservedObject var model: WindowRules
    @ObservedObject var shortcut: PlacementShortcut
    @ObservedObject var updater: UpdateChecker
    private var palette: SettingsPalette { model.theme.palette }
    @StateObject private var diagnostics = DiagnosticsPresentation()

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.permissionState == .unavailable { permissionBanner }
            if model.settingsPage == .general {
                ScrollView { general.padding(24).frame(maxWidth: 870, alignment: .leading) }
            } else if model.settingsPage == .settings {
                ScrollView { settingsLayout.padding(24).frame(maxWidth: 870, alignment: .leading) }
            } else {
                HSplitView {
                    sidebar.frame(minWidth: 210, idealWidth: 237, maxWidth: 325)
                    ScrollView { layoutContent.padding(24).frame(maxWidth: 840, alignment: .leading) }
                        .frame(minWidth: 400)
                }
            }
        }
        .background(palette.surface)
        .preferredColorScheme(model.theme.preferredScheme)
        .tint(palette.usesSystemColors ? nil : palette.action)
        .font(SettingsTypeface.font(model.language, size: 13))
        .environment(\.locale, model.language.locale)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
        .sheet(item: presentedSheet) { sheet in
            switch sheet {
            case .diagnostics: DiagnosticsView(language: model.language)
            case let .guide(guide):
                LaunchGuideView(guide: guide, language: model.language, palette: palette) { model.dismissLaunchGuide() }
            }
        }
    }

    private var presentedSheet: Binding<SettingsSheet?> {
        Binding(get: {
            if let guide = model.launchGuide { return .guide(guide) }
            return diagnostics.shown ? .diagnostics : nil
        }, set: { sheet in
            guard sheet == nil else { return }
            model.dismissLaunchGuide()
            diagnostics.shown = false
        })
    }

    private var header: some View {
        HStack {
            Text("Window Defaults").font(SettingsTypeface.font(.english, size: 21, strong: true))
            Spacer()
            SettingsPageSwitch(page: $model.settingsPage, language: model.language,
                               accent: palette.controlColor)
                .frame(width: 360, height: 30)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.line).frame(height: 1) }
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "accessibility")
            Text(tr("macOS could not confirm Accessibility access for this running copy."))
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(tr("Recheck")) { model.recheckAccessibility() }
            Button(tr("Open Accessibility Settings")) { model.openAccessibilitySettings() }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(palette.permission)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                model.selection.removeAll()
            } label: {
                Label(tr("Defaults"), systemImage: "slider.horizontal.3")
                    .font(SettingsTypeface.font(model.language, size: 14, strong: true))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(model.selection.isEmpty ? palette.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)

            HStack {
                Text(tr("Configured Apps")).font(SettingsTypeface.font(model.language, size: 13, strong: true))
                Spacer()
                addApps
                Button {
                    if let id = model.selection.first { model.remove(id) }
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 18, height: 18)
                        .accessibilityLabel(tr("Remove Selected App"))
                }
                .buttonStyle(.borderless)
                .disabled(model.selection.count != 1)
                .help(tr("Remove Selected App"))
            }
            .padding(.horizontal, 14)

            AppSelectionList(rules: model.rules, selection: $model.selection, language: model.language,
                             selectionColor: palette.selectionColor)
            .overlay {
                if model.rules.isEmpty {
                    Text(tr("Add an app to set its window layout."))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .allowsHitTesting(false)
                }
            }

            HStack(spacing: 12) {
                Button(tr("Select All")) { model.selection = Set(model.rules.map(\.id)) }
                    .disabled(model.rules.isEmpty)
                Button(tr("Deselect All")) { model.selection.removeAll() }
                    .disabled(model.selection.isEmpty)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 14)
            .padding(.bottom, 4)
        }
        .padding(.vertical, 14)
        .background(palette.sidebar)
    }

    private var addApps: some View {
        Menu {
            Button(tr("Choose from Applications…")) {
                if let id = model.addApp() { model.selection = [id] }
            }
            let running = model.runningApps
            if !running.isEmpty {
                Divider()
                ForEach(running, id: \.processIdentifier) { app in
                    if let id = app.bundleIdentifier {
                        Button(app.localizedName ?? id) {
                            model.add(id: id, name: app.localizedName ?? id)
                            model.selection = [id]
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "plus").accessibilityLabel(tr("Add App"))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(tr("Add App"))
    }

    private var layoutContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.selection.isEmpty {
                heading(tr("Defaults"))
                Text(tr("Used by new rules, apps set to Use Defaults, and the shortcut for unregistered apps."))
                    .foregroundStyle(.secondary)
                LayoutEditor(model: model, layout: Binding(get: { model.defaultLayout }, set: { model.setDefaultLayout($0) }))
                Button(tr("Restore Defaults")) { model.setDefaultLayout(WindowLayout()) }
            } else if model.selection.count == 1,
                      let rule = model.rules.first(where: { model.selection.contains($0.id) }) {
                ruleDetails(rule)
            } else {
                heading(model.language.format("%d apps selected", model.selection.count))
                Text(tr("Apply each app’s saved layout to its open windows."))
                    .foregroundStyle(.secondary)
            }
            Divider()
            batchActions
        }
    }

    private var batchActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(tr("Apply to All Apps")) { applyBatch(Set(model.rules.map(\.id))) }
                    .disabled(!model.hasPermission || model.rules.isEmpty)
                Button(tr("Apply to Selected Apps")) { applyBatch(model.selection) }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.control)
                    .disabled(!model.hasPermission || model.selection.isEmpty)
            }
            if let result = model.batchResult {
                Text(model.language.format("Windows arranged: %d · Unmatched: %d · Apps without windows: %d",
                                           result.applied, result.unmatched, result.appsWithoutWindows))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func applyBatch(_ ids: Set<String>) {
        NSApp.keyWindow?.makeFirstResponder(nil)
        model.applyToApps(ids)
    }

    private var settingsLayout: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(tr("Settings Window"))
            Text(tr("Use the active-window shortcut while Settings is focused to apply this layout."))
                .foregroundStyle(.secondary)
            Toggle(tr("Apply Settings Window Layout at Launch"), isOn: Binding(
                get: { model.applySettingsLayoutAtLaunch },
                set: { model.setApplySettingsLayoutAtLaunch($0) }
            )).tint(palette.control)
            LayoutEditor(model: model, layout: Binding(
                get: { model.settingsLayout }, set: { model.setSettingsLayout($0) }
            ), minimum: SettingsWindow.minimumFrameSize)
            HStack {
                Button(tr("Restore Defaults")) { model.setSettingsLayout(.settingsDefault) }
                Button(tr("Apply Now")) {
                    let window = NSApp.keyWindow as? SettingsWindow
                    window?.makeFirstResponder(nil)
                    window?.apply(model.settingsLayout)
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.control)
            }
        }
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(tr("General"))
            Group {
                subheading(tr("Startup and Quit"))
                Toggle(tr("Launch at Login"), isOn: Binding(
                    get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                    set: { model.setLaunchAtLogin($0) }
                )).tint(palette.control)
                if model.loginStatus == .requiresApproval {
                    Button(tr("Open Login Items")) { SMAppService.openSystemSettingsLoginItems() }
                }
                if let loginMessage = model.loginMessage {
                    Text(model.language.format("Could not change the login setting. %@", loginMessage))
                        .foregroundStyle(.secondary)
                }
                Toggle(tr("Show Settings at Launch"), isOn: Binding(
                    get: { model.showSettingsAtLaunch }, set: { model.setShowSettingsAtLaunch($0) }
                )).tint(palette.control)
                Toggle(tr("Confirm Before Quitting"), isOn: Binding(
                    get: { model.confirmQuit }, set: { model.setConfirmQuit($0) }
                )).tint(palette.control)
                Toggle(tr("Apply to New Windows"), isOn: Binding(
                    get: { model.enabled }, set: { model.setEnabled($0) }
                )).tint(palette.control)
            }
            Divider()
            HStack {
                Label(tr("Apply Layout to Active Window"), systemImage: "keyboard")
                Text(shortcut.keys.label).monospaced()
                Spacer()
                Button(tr("Change Shortcut…")) { shortcut.edit() }
                    .popover(isPresented: $shortcut.isEditing) { ShortcutSettings(shortcut: shortcut, language: model.language) }
            }
            if !shortcut.available && !shortcut.isEditing {
                Text(tr(shortcut.warning ?? "That shortcut is already in use or unavailable."))
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                subheading(tr("Accessibility"))
                Spacer()
                Text(tr(permissionLabel)).foregroundStyle(.secondary)
                Button(tr("Recheck")) { model.recheckAccessibility() }
                if model.permissionState == .unavailable {
                    Button(tr("Open Accessibility Settings")) { model.openAccessibilitySettings() }
                }
            }
            if model.permissionState == .unavailable {
                Text(model.language.format("Running copy: %@", Bundle.main.bundleURL.path))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text(tr("If the switch is already on, remove that entry and add this copy again."))
                    .foregroundStyle(.secondary)
                Button(tr("Reveal Running App")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }
            Divider()
            themePicker
            Divider()
            HStack {
                Picker(tr("Language"), selection: Binding(
                    get: { model.language }, set: { model.setLanguage($0) }
                )) {
                    ForEach(AppLanguage.allCases) { language in Text(language.name).tag(language) }
                }
                .fixedSize()
                Spacer()
                Text("Window Defaults \(UpdateChecker.version) · by.Nerka with ChatGPT").foregroundStyle(.secondary)
            }
            UpdateSettings(updater: updater, language: model.language, controlTint: palette.control)
            Divider()
            Button(tr("View Diagnostics…")) { diagnostics.shown = true }
            Button(tr("What’s New…")) { model.showReleaseNotes() }
        }
    }

    private var permissionLabel: String {
        switch model.permissionState {
        case .checking: "Checking Access…"
        case .granted: "Allowed"
        case .unavailable: "Access Unconfirmed"
        }
    }

    private var themePicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            subheading(tr("Appearance"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 169), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(SettingsTheme.allCases) { theme in
                    let samples = theme.palette
                    let selected = model.theme == theme
                    Button { model.setTheme(theme) } label: {
                        HStack(spacing: 7) {
                            HStack(spacing: 1) {
                                Rectangle().fill(samples.surface)
                                Rectangle().fill(samples.sidebar)
                                Rectangle().fill(samples.action)
                            }
                            .frame(width: 28, height: 15)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line) }
                            Text(tr(theme.title)).lineLimit(1)
                            Spacer(minLength: 0)
                            if selected { Image(systemName: "checkmark").foregroundStyle(palette.action) }
                        }
                        .padding(7)
                        .background(selected ? palette.selection : palette.sidebar, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func ruleDetails(_ rule: WindowRule) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(rule.name)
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
            .fixedSize()

            if rule.layout != nil {
                LayoutEditor(model: model, layout: Binding(
                    get: { model.rules.first(where: { $0.id == rule.id })?.layout ?? model.defaultLayout },
                    set: { model.setLayout($0, for: rule.id) }
                ), appID: rule.id)
                .id(rule.id)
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
                Text(measurement.description(in: model.language)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func decimal(_ value: CGFloat) -> String {
        Double(value).formatted(.number.precision(.fractionLength(0...1)).locale(model.language.locale))
    }

    private func heading(_ text: String) -> Text { Text(text).font(SettingsTypeface.font(model.language, size: 24, strong: true)) }
    private func subheading(_ text: String) -> Text { Text(text).font(SettingsTypeface.font(model.language, size: 14, strong: true)) }
    private func tr(_ key: String) -> String { model.language.text(key) }
    private enum RuleMode: Hashable { case inherited, custom, captured }
}

private final class DiagnosticsPresentation: ObservableObject {
    @Published var shown = false
}

private enum SettingsSheet: Identifiable {
    case diagnostics, guide(LaunchGuide)

    var id: String {
        switch self {
        case .diagnostics: "diagnostics"
        case let .guide(guide): guide.id
        }
    }
}
