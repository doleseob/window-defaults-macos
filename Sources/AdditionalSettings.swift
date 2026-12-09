import SwiftUI

struct UpdateSettings: View {
    @ObservedObject var updater: UpdateChecker
    let language: AppLanguage
    let controlTint: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle(language.text("Check for Updates at Launch"), isOn: Binding(
                    get: { updater.checkAtLaunch }, set: { updater.setCheckAtLaunch($0) }
                )).tint(controlTint)
                Spacer()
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
