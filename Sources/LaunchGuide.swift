import Foundation

struct LaunchGuide: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case welcome, update }

    let version: String
    let kind: Kind
    var id: String { version + ":" + kind.rawValue }

    static func pending(version: String?, acknowledged: String?, hasPreviousInstall: Bool,
                        arguments: [String], saved: String? = nil) -> Self? {
        guard let version, !version.isEmpty else { return nil }
        if arguments.contains("--clean-install") {
            return Self(version: version, kind: .welcome)
        }
        if let kind = Kind.allCases.first(where: { Self(version: version, kind: $0).id == saved }) {
            return Self(version: version, kind: kind)
        }
        guard acknowledged != version else { return nil }
        let updated = arguments.contains("--updated-install") || hasPreviousInstall || acknowledged != nil
        return Self(version: version, kind: updated ? .update : .welcome)
    }

    static func releaseNotes(for version: String, in bundle: Bundle = .main) -> [String] {
        guard let url = bundle.url(forResource: "ReleaseNotes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let notes = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [] }
        return notes[version] ?? []
    }
}
