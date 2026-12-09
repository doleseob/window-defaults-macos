import SwiftUI

struct LaunchGuideView: View {
    let guide: LaunchGuide
    let language: AppLanguage
    let palette: SettingsPalette
    let finish: () -> Void

    @StateObject private var tutorial = TutorialProgress()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: guide.kind == .update ? "sparkles" : "macwindow")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(palette.action)
                    .frame(width: 44, height: 44)
                    .background(palette.selection, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr(guide.kind == .update ? "What’s New in Window Defaults" : "Welcome to Window Defaults"))
                        .font(SettingsTypeface.font(language, size: 21, strong: true))
                    Text(language.format("Version %@", guide.version)).foregroundStyle(.secondary)
                }
            }
            Divider()
            if guide.kind == .update { changes } else { walkthrough }
        }
        .padding(24)
        .frame(width: 490)
    }

    private var changes: some View {
        VStack(alignment: .leading, spacing: 14) {
            let notes = LaunchGuide.releaseNotes(for: guide.version)
            if notes.isEmpty {
                Text(tr("Window Defaults is ready to use."))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(notes.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Image(systemName: "circle.fill").font(.system(size: 5))
                            .foregroundStyle(palette.action)
                            .accessibilityHidden(true)
                        Text(tr(notes[index])).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Spacer()
                Button(tr("Continue"), action: finish)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.control)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var walkthrough: some View {
        let step = TutorialProgress.steps[tutorial.step]
        return VStack(alignment: .leading, spacing: 11) {
            Label(tr(step.title), systemImage: step.symbol)
                .font(SettingsTypeface.font(language, size: 16, strong: true))
            Text(tr(step.detail)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 45, alignment: .topLeading)
            HStack {
                Text(language.format("Step %d of %d", tutorial.step + 1, TutorialProgress.steps.count))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Skip Tutorial"), action: finish).keyboardShortcut(.cancelAction)
                if tutorial.step > 0 { Button(tr("Back")) { tutorial.step -= 1 } }
                Button(tr(tutorial.isLastStep ? "Done" : "Next")) {
                    if tutorial.isLastStep { finish() } else { tutorial.step += 1 }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.control)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func tr(_ key: String) -> String { language.text(key) }
}

private final class TutorialProgress: ObservableObject {
    @Published var step = 0
    var isLastStep: Bool { step == Self.steps.count - 1 }

    static let steps = [
        (title: "Allow Window Access", symbol: "accessibility",
         detail: "Open General to allow Accessibility access so Window Defaults can arrange windows in other apps."),
        (title: "Choose Apps and Layouts", symbol: "macwindow",
         detail: "Add apps in Layouts, then choose a size and screen anchor. Use Preview on Display to see where a window will open."),
        (title: "Arrange the Active Window", symbol: "keyboard",
         detail: "Use the active-window shortcut to apply a layout right away. Change the shortcut in General.")
    ]
}
