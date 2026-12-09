import Combine
import Foundation
import OSLog

final class DiagnosticLog: ObservableObject {
    static let byteLimit = 64 * 1024
    static let entryLimit = 120
    static let shared = DiagnosticLog(file: defaultFile())

    enum Level: String, Codable { case info = "Info", warning = "Warning", error = "Error" }
    enum Area: String, Codable {
        case app = "App", accessibility = "Accessibility", placement = "Window Placement"
        case updates = "Updates", shortcuts = "Shortcuts", login = "Login"
    }

    struct Entry: Codable, Identifiable {
        let id: UUID
        let date: Date
        let level: Level
        let area: Area
        let message: String
    }

    @Published private(set) var entries: [Entry]
    private let file: URL?
    private let writes = DispatchQueue(label: "local.windowdefaults.diagnostics", qos: .utility)
    private static let logger = Logger(subsystem: "local.windowdefaults.app", category: "Diagnostics")

    init(file: URL?) {
        self.file = file
        entries = file.flatMap(Self.load) ?? []
    }

    func record(_ level: Level, _ area: Area, _ message: String, at date: Date = .now) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.record(level, area, message, at: date) }
            return
        }
        let detail = String(message.prefix(160))
        if level != .info, entries.reversed().contains(where: {
            $0.level == level && $0.area == area && $0.message == detail
                && abs(date.timeIntervalSince($0.date)) < 30
        }) {
            return
        }

        var recent = Array((entries + [Entry(id: UUID(), date: date, level: level, area: area, message: detail)])
                           .suffix(Self.entryLimit))
        let encoder = JSONEncoder()
        guard var content = try? encoder.encode(recent) else { return }
        while content.count > Self.byteLimit && !recent.isEmpty {
            recent.removeFirst()
            guard let trimmed = try? encoder.encode(recent) else { return }
            content = trimmed
        }
        entries = recent

        guard let file else { return }
        let snapshot = content
        writes.async {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
                try snapshot.write(to: file, options: .atomic)
            } catch {
                Self.logger.error("Could not save the local diagnostics file.")
            }
        }
    }

    func flushWrites() {
        writes.sync {}
    }

    private static func defaultFile() -> URL? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("diagnostics.json")
    }

    private static func load(_ file: URL) -> [Entry]? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: byteLimit + 1), data.count <= byteLimit,
              let records = try? JSONDecoder().decode([Entry].self, from: data) else { return nil }
        return Array(records.suffix(entryLimit))
    }
}

struct CrashReport: Identifiable {
    let url: URL
    let date: Date
    var id: URL { url }

    static func recent(executable: String, bundleID: String?, in folders: [URL]? = nil) -> [Self] {
        let folders = folders ?? FileManager.default.urls(for: .libraryDirectory, in: [.userDomainMask, .localDomainMask])
            .map { $0.appendingPathComponent("Logs/DiagnosticReports", isDirectory: true) }
        guard !executable.isEmpty else { return [] }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]

        let candidates = folders.flatMap { folder in
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        }.compactMap { url -> CrashReport? in
            guard url.lastPathComponent.hasPrefix(executable + "-") || url.lastPathComponent.hasPrefix(executable + "_"),
                  ["ips", "crash"].contains(url.pathExtension.lowercased()),
                  let info = try? url.resourceValues(forKeys: Set(keys)),
                  info.isRegularFile == true, info.isSymbolicLink != true else { return nil }
            return CrashReport(url: url, date: info.contentModificationDate ?? .distantPast)
        }.sorted { $0.date > $1.date }

        return Array(candidates.lazy.filter { matchesBundle($0.url, executable: executable, bundleID: bundleID) }.prefix(5))
    }

    private static func matchesBundle(_ url: URL, executable: String, bundleID: String?) -> Bool {
        guard let bundleID else { return true }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4096) else { return false }

        if url.pathExtension.lowercased() == "ips" {
            let firstLine = Data(head.prefix { $0 != 0x0A })
            if let fields = try? JSONSerialization.jsonObject(with: firstLine) as? [String: Any],
               let reported = fields["bundleID"] as? String {
                return reported == bundleID
            }
        } else if let text = String(data: head, encoding: .utf8),
                  let identifier = text.split(separator: "\n").first(where: { $0.hasPrefix("Identifier:") }) {
            let reported = identifier.dropFirst("Identifier:".count).trimmingCharacters(in: .whitespaces)
            return reported == bundleID || reported == executable
        }
        return true
    }
}
