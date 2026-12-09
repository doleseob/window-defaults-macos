import AppKit
import Combine
import CryptoKit
import Security

struct ReleaseVersion: Comparable {
    private let components: [Int]

    init?(_ value: String) {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard parts.count == 3, numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
              numbers.map(String.init).joined(separator: ".") == value else { return nil }
        components = numbers
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

struct UpdateRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let digest: String?
    }

    let tagName: String
    let assets: [Asset]

    var version: String { String(tagName.dropFirst()) }

    func installer(newerThan current: String) throws -> Asset? {
        guard tagName.hasPrefix("v"), let latest = ReleaseVersion(version),
              let installed = ReleaseVersion(current) else { throw UpdateError.invalidRelease }
        guard latest > installed else { return nil }
        guard let installer = assets.first(where: { $0.name == "WindowDefaults-\(version).pkg" }),
              let digest = installer.digest, digest.hasPrefix("sha256:"),
              digest.dropFirst(7).count == 64,
              digest.dropFirst(7).utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw UpdateError.invalidRelease
        }
        return installer
    }
}

enum UpdateError: Error {
    case missingCLI, requestFailed, invalidRelease, checksumMismatch, cannotOpenInstaller, incompatibleSignature

    var message: String {
        switch self {
        case .missingCLI: "Install GitHub CLI and sign in to access private updates."
        case .requestFailed: "Could not reach private updates. Check your connection and GitHub CLI sign-in."
        case .invalidRelease: "The update has no verifiable installer."
        case .checksumMismatch: "Installer verification failed."
        case .cannotOpenInstaller: "Could not open macOS Installer."
        case .incompatibleSignature: "The update has a different signing identity and could affect macOS permissions."
        }
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    private nonisolated static let repository = "doleseob/window-defaults-macos"

    enum State {
        case idle, checking, current, downloading, installerOpened
        case available(UpdateRelease, UpdateRelease.Asset)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var checkAtLaunch: Bool
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        checkAtLaunch = defaults.object(forKey: "checkForUpdatesAtLaunch") == nil
            || defaults.bool(forKey: "checkForUpdatesAtLaunch")
    }

    var busy: Bool {
        switch state {
        case .checking, .downloading: true
        default: false
        }
    }

    func setCheckAtLaunch(_ value: Bool) {
        checkAtLaunch = value
        defaults.set(value, forKey: "checkForUpdatesAtLaunch")
    }

    func check() {
        guard !busy else { return }
        state = .checking
        let version = Self.version
        Task {
            do {
                let result = try await Task.detached(priority: .utility) { try Self.latestRelease() }.value
                if let installer = try result.installer(newerThan: version) {
                    state = .available(result, installer)
                    DiagnosticLog.shared.record(.info, .updates, "Version \(result.version) is available.")
                } else {
                    state = .current
                }
            } catch {
                reportFailure(error)
            }
        }
    }

    func install() {
        guard case let .available(release, asset) = state else { return }
        state = .downloading
        Task {
            do {
                let url = try await Task.detached(priority: .utility) {
                    let url = try Self.download(release: release, asset: asset)
                    do {
                        try Self.verifySigningContinuity(for: url, currentApp: Bundle.main.bundleURL)
                        return url
                    } catch {
                        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                        throw error
                    }
                }.value
                guard NSWorkspace.shared.open(url) else {
                    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                    throw UpdateError.cannotOpenInstaller
                }
                state = .installerOpened
                DiagnosticLog.shared.record(.info, .updates, "Opened the installer for version \(release.version).")
            } catch {
                reportFailure(error)
            }
        }
    }

    private func reportFailure(_ error: Error) {
        let message = (error as? UpdateError ?? .requestFailed).message
        state = .failed(message)
        DiagnosticLog.shared.record(.error, .updates, message)
    }

    nonisolated static func latestRelease() throws -> UpdateRelease {
        let data = try runGitHub(["api", "--hostname", "github.com", "repos/\(repository)/releases/latest"], timeout: 30)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(UpdateRelease.self, from: data)
    }

    nonisolated static func download(release: UpdateRelease, asset: UpdateRelease.Asset) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("WindowDefaults-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        do {
            let installer = folder.appendingPathComponent(asset.name)
            _ = try runGitHub(["release", "download", release.tagName, "--repo", "github.com/\(repository)",
                               "--pattern", asset.name, "--output", installer.path], timeout: 180)
            guard let digest = asset.digest, try checksum(installer) == digest else {
                throw UpdateError.checksumMismatch
            }
            return installer
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    nonisolated static func checksum(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let data = try file.read(upToCount: 64 * 1024), !data.isEmpty { hash.update(data: data) }
        return "sha256:" + hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func verifySigningContinuity(for installer: URL, currentApp: URL) throws {
        var current: SecStaticCode?
        guard SecStaticCodeCreateWithPath(currentApp as CFURL, [], &current) == errSecSuccess, let current else {
            throw UpdateError.incompatibleSignature
        }
        var signingInfo: CFDictionary?
        guard SecCodeCopySigningInformation(current, SecCSFlags(rawValue: kSecCSSigningInformation), &signingInfo) == errSecSuccess,
              let values = signingInfo as? [String: Any] else { throw UpdateError.incompatibleSignature }
        guard values[kSecCodeInfoTeamIdentifier as String] != nil else { return }

        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(current, [], &requirement) == errSecSuccess, let requirement else {
            throw UpdateError.incompatibleSignature
        }
        let expanded = installer.deletingLastPathComponent().appendingPathComponent("expanded", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: expanded) }
        let unpack = Process()
        unpack.executableURL = URL(fileURLWithPath: "/usr/sbin/pkgutil")
        unpack.arguments = ["--expand-full", installer.path, expanded.path]
        unpack.standardOutput = FileHandle.nullDevice
        unpack.standardError = FileHandle.nullDevice
        try unpack.run()
        unpack.waitUntilExit()
        guard unpack.terminationStatus == 0 else { throw UpdateError.incompatibleSignature }
        let candidate = expanded.appendingPathComponent("WindowDefaults-component.pkg/Payload/Window Defaults.app")
        var replacement: SecStaticCode?
        guard SecStaticCodeCreateWithPath(candidate as CFURL, [], &replacement) == errSecSuccess, let replacement,
              SecStaticCodeCheckValidity(replacement, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), requirement) == errSecSuccess else {
            throw UpdateError.incompatibleSignature
        }
    }

    private nonisolated static func runGitHub(_ args: [String], timeout: Double) throws -> Data {
        let locations = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh"]
        guard let path = locations.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw UpdateError.missingCLI
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        var environment = ProcessInfo.processInfo.environment
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let deadline = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: deadline)
        defer { deadline.cancel() }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError.requestFailed }
        return data
    }
}
