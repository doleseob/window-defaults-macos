import SwiftUI

struct UpdateSettings: View {
    @ObservedObject var updater: UpdateChecker
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Window Defaults \(UpdateChecker.version) · by.nerka")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle(language.text("Check for Updates at Launch"), isOn: Binding(
                    get: { updater.checkAtLaunch }, set: { updater.setCheckAtLaunch($0) }
                ))
                Button(language.text("Check for Updates…")) { updater.check() }.disabled(updater.busy)
            }
            switch updater.state {
            case .idle:
                EmptyView()
            case .checking:
                Text(language.text("Checking for updates…")).foregroundStyle(.secondary)
            case .current:
                Text(language.text("You’re up to date.")).foregroundStyle(.secondary)
            case let .available(release, _):
                HStack {
                    Text(language.format("Version %@ is available.", release.version))
                    Button(language.text("Install Update…")) { updater.install() }
                }
            case .downloading:
                Text(language.text("Downloading and verifying the update…")).foregroundStyle(.secondary)
            case .installerOpened:
                Text(language.text("Continue in macOS Installer. Window Defaults will reopen after installation."))
                    .foregroundStyle(.secondary)
            case let .failed(message):
                Text(language.text(message)).foregroundStyle(.secondary)
            }
        }
    }
}

struct BatchAppPicker: View {
    @ObservedObject var model: WindowRules

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.language.text("Apply to Selected Apps…")).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.rules) { rule in
                        Toggle(rule.name, isOn: Binding(
                            get: { model.batchSelection.contains(rule.id) },
                            set: { selected in
                                if selected { model.batchSelection.insert(rule.id) }
                                else { model.batchSelection.remove(rule.id) }
                            }
                        ))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button(model.language.text("Cancel")) { model.selectAppsForBatch = false }
                    .keyboardShortcut(.cancelAction)
                Button(model.language.text("Apply")) {
                    model.selectAppsForBatch = false
                    model.applyToApps(model.batchSelection)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.batchSelection.isEmpty || !model.hasPermission)
            }
        }
        .padding(18)
        .frame(width: 340, height: 320)
    }
}

struct ShortcutSettings: View {
    @ObservedObject var shortcut: PlacementShortcut
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ForEach(ShortcutKeys.modifierChoices, id: \.mask) { modifier in
                    Toggle(modifier.symbol, isOn: Binding(
                        get: { shortcut.draftModifiers & modifier.mask != 0 },
                        set: { enabled in
                            if enabled { shortcut.draftModifiers |= modifier.mask }
                            else { shortcut.draftModifiers &= ~modifier.mask }
                        }
                    ))
                    .accessibilityLabel(language.text(modifier.title))
                }
                Picker(language.text("Key"), selection: $shortcut.draftCode) {
                    ForEach(ShortcutKeys.choices) { key in Text(language.text(key.title)).tag(key.code) }
                }
                .fixedSize()
            }
            if let warning = shortcut.warning {
                Text(language.text(warning)).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(language.text("Cancel")) { shortcut.isEditing = false }
                Button(language.text("Save Shortcut")) { shortcut.saveDraft() }
            }
        }
        .padding(16)
        .frame(width: 365, alignment: .leading)
    }
}
