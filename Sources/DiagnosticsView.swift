import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject private var log = DiagnosticLog.shared
    @StateObject private var reports = CrashReportList()
    @Environment(\.dismiss) private var dismiss
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(tr("Diagnostics")).font(SettingsTypeface.font(language, size: 20, strong: true))
            Text(tr("App events are limited to 64 KiB. macOS crash reports open in Console."))
                .foregroundStyle(.secondary)

            Text(tr("App Events")).font(.headline)
            ScrollView {
                Text(log.entries.isEmpty ? tr("Recent app events will appear here.") : eventText)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(8)
            }
            .frame(height: 164)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

            Text(tr("Crash Reports")).font(.headline)
            if reports.loading {
                ProgressView().controlSize(.small).accessibilityLabel(tr("Looking for Crash Reports…"))
            } else if reports.items.isEmpty {
                Text(tr("Recent Window Defaults crash reports will appear here.")).foregroundStyle(.secondary)
            } else {
                ForEach(reports.items) { item in
                    HStack {
                        Text(item.date.formatted(date: .abbreviated, time: .shortened))
                        Spacer()
                        Button(tr("Open in Console")) { open(item) }
                    }
                }
            }

            HStack {
                Button(tr("Refresh Crash Reports")) { reports.reload() }
                    .disabled(reports.loading)
                Spacer()
                Button(tr("Close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 540)
        .onAppear { reports.reload() }
    }

    private var eventText: String {
        log.entries.reversed().map { entry in
            let time = entry.date.formatted(.dateTime.month().day().hour().minute().second().locale(language.locale))
            return "\(time)  \(tr(entry.level.rawValue)) · \(tr(entry.area.rawValue))\n\(tr(entry.message))"
        }.joined(separator: "\n\n")
    }

    private func open(_ report: CrashReport) {
        let workspace = NSWorkspace.shared
        if let console = workspace.urlForApplication(withBundleIdentifier: "com.apple.Console") {
            workspace.open([report.url], withApplicationAt: console, configuration: NSWorkspace.OpenConfiguration(),
                           completionHandler: nil)
        } else {
            workspace.open(report.url)
        }
    }

    private func tr(_ key: String) -> String { language.text(key) }
}

@MainActor
private final class CrashReportList: ObservableObject {
    @Published private(set) var items: [CrashReport] = []
    @Published private(set) var loading = false

    func reload() {
        guard !loading else { return }
        loading = true
        let executable = Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String ?? "WindowDefaults"
        let identifier = Bundle.main.bundleIdentifier
        Task {
            items = await Task.detached(priority: .utility) {
                CrashReport.recent(executable: executable, bundleID: identifier)
            }.value
            loading = false
        }
    }
}
