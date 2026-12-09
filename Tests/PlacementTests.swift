import CoreGraphics
import Foundation

@main
enum PlacementTests {
    static func main() throws {
        let retina = Display(id: "retina",
                             bounds: CGRect(x: 0, y: 0, width: 1440, height: 900),
                             visible: CGRect(x: 0, y: 24, width: 1440, height: 820), scale: 2)
        let external = Display(id: "external",
                               bounds: CGRect(x: -1920, y: -120, width: 1920, height: 1080),
                               visible: CGRect(x: -1920, y: -96, width: 1920, height: 1056), scale: 1)
        var pointLayout = WindowLayout(sizeMode: .points)
        pointLayout.pointWidth = 860
        pointLayout.pointHeight = 480
        precondition(pointLayout.frame(on: retina).size == CGSize(width: 860, height: 480))
        precondition(pointLayout.frame(on: external).size == CGSize(width: 860, height: 480))
        pointLayout.pointWidth = 0
        precondition(pointLayout.pointWidth == 1)

        var percentLayout = WindowLayout(anchor: .topLeft)
        percentLayout.widthPercent = 60
        percentLayout.heightPercent = 50
        precondition(percentLayout.frame(on: retina) == CGRect(x: 0, y: 24, width: 864, height: 450))
        precondition(percentLayout.frame(on: external) == CGRect(x: -1920, y: -96, width: 1152, height: 540))
        percentLayout.widthPercent = 200
        percentLayout.heightPercent = -30
        precondition(percentLayout.widthPercent == 100 && percentLayout.heightPercent == 0.01)
        let encoded = try JSONEncoder().encode(percentLayout)
        let decoded = try JSONDecoder().decode(WindowLayout.self, from: encoded)
        precondition(decoded.widthPercent == 100 && decoded.heightPercent == 0.01)
        precondition(decoded.frame(on: retina).height == 1)

        let measured = WindowMeasurement(size: CGSize(width: 800.5, height: 450))
        precondition(measured.description(in: .english) == "Measured: 800.5 × 450 pt")
        precondition(!AccessibleWindow.matches(CGRect(x: 0, y: 0, width: 800.5, height: 450),
                                               CGRect(x: 0, y: 0, width: 800, height: 450)))

        let expectedOrigins = [
            CGPoint(x: 0, y: 24), CGPoint(x: 320, y: 24), CGPoint(x: 640, y: 24),
            CGPoint(x: 0, y: 209), CGPoint(x: 320, y: 209), CGPoint(x: 640, y: 209),
            CGPoint(x: 0, y: 394), CGPoint(x: 320, y: 394), CGPoint(x: 640, y: 394)
        ]
        for (anchor, origin) in zip(WindowAnchor.allCases, expectedOrigins) {
            let layout = WindowLayout(sizeMode: .points, anchor: anchor)
            precondition(layout.frame(on: retina).origin == origin)
        }
        var oversized = WindowLayout(sizeMode: .points)
        oversized.pointWidth = 10000
        oversized.pointHeight = 10000
        precondition(oversized.frame(on: retina) == retina.visible)
        let initial = WindowLayout().frame(on: retina)
        precondition(retina.visible.contains(initial) && abs(initial.midX - retina.visible.midX) <= 0.5)
        precondition(abs(initial.midY - retina.visible.midY) <= 0.5)

        let example = CGRect(x: -1700, y: 75, width: 1450, height: 800)
        precondition(Display.containing(example, in: [retina, external])?.id == external.id)
        let captured = WindowPlacement(frame: example, display: external)
        precondition(captured.frame(on: external) == example)
        precondition(retina.visible.contains(captured.frame(on: retina)))

        let legacyData = Data("""
        [{"id":"example.browser","name":"Browser","placement":{"displayID":"external","x":220,"y":171,"width":1450,"height":800}},
         {"id":"example.editor","name":"Editor"},
         {"id":"example.terminal","name":"Terminal","layout":{"sizeMode":"pixels","pixelWidth":1400,"pixelHeight":850,"anchor":"center"}}]
        """.utf8)
        let legacyDecoder = JSONDecoder()
        legacyDecoder.userInfo[WindowLayout.previousDisplayScale] = 2.0
        let migrated = try legacyDecoder.decode([WindowRule].self, from: legacyData)
        precondition(migrated[0].layout == nil && migrated[0].placement?.frame(on: external) == example)
        precondition(migrated[1].layout == nil && migrated[1].placement == nil)
        precondition(migrated[2].layout?.sizeMode == .points && migrated[2].layout?.pointWidth == 700)
        precondition(migrated[2].layout?.pointHeight == 425)
        let persisted = try JSONEncoder().encode(migrated[2])
        let stored = try JSONDecoder().decode(WindowRule.self, from: persisted)
        precondition(stored.layout?.pointWidth == 700 && stored.layout?.pointHeight == 425)
        try testReleaseSelection()
        testWindowReadiness()
        testPermissionRecheck()
        testSettingsLayout()
        try testStoredPreviewPosition()
        try testDiagnostics()
        testUnitConversion()
        testLaunchGuide()
        print("Placement, unit conversion, preview labels, launch guides, diagnostics and release selection passed.")
    }

    private static func testUnitConversion() {
        let display = Display(id: "wide", bounds: CGRect(x: 0, y: 0, width: 2560, height: 1440),
                              visible: CGRect(x: 0, y: 24, width: 2560, height: 1368), scale: 2)
        var layout = WindowLayout.settingsDefault
        let expected = layout.frame(on: display)
        precondition(layout.previewLabel(in: .english) == "Preview · 60 × 60%")
        layout.convertSize(to: .points, on: display)
        precondition(layout.pointWidth == 1536 && layout.pointHeight == 864)
        precondition(layout.previewLabel(in: .english) == "Preview · 1,536 × 864 pt")
        precondition(layout.frame(on: display) == expected)
        layout.pointWidth = 601.5
        layout.pointHeight = 419
        let edited = layout.frame(on: display)
        layout.convertSize(to: .proportional, on: display)
        precondition(abs(layout.widthPercent - (601.5 / 2560 * 100)) < 0.0001)
        precondition(layout.frame(on: display) == edited)
        layout.convertSize(to: .points, on: display)
        precondition(layout.frame(on: display) == edited)

        let minimum = CGSize(width: 620, height: 448)
        layout.pointWidth = 1
        layout.pointHeight = 1
        let minimumFrame = layout.frame(on: display, minimum: minimum)
        layout.convertSize(to: .proportional, on: display, minimum: minimum)
        precondition(layout.frame(on: display, minimum: minimum) == minimumFrame)
    }

    private static func testLaunchGuide() {
        let version = "0.8.0"
        precondition(LaunchGuide.pending(version: version, acknowledged: nil, hasPreviousInstall: false,
                                         arguments: [])?.kind == .welcome)
        precondition(LaunchGuide.pending(version: version, acknowledged: nil, hasPreviousInstall: true,
                                         arguments: [])?.kind == .update)
        precondition(LaunchGuide.pending(version: version, acknowledged: nil, hasPreviousInstall: false,
                                         arguments: ["--updated-install"])?.kind == .update)
        precondition(LaunchGuide.pending(version: version, acknowledged: "0.7.0", hasPreviousInstall: true,
                                         arguments: ["--clean-install"])?.kind == .welcome)
        precondition(LaunchGuide.pending(version: version, acknowledged: version, hasPreviousInstall: true,
                                         arguments: []) == nil)
        precondition(LaunchGuide.pending(version: version, acknowledged: version, hasPreviousInstall: true,
                                         arguments: [], saved: "0.8.0:welcome")?.kind == .welcome)
        precondition(LaunchGuide.pending(version: version, acknowledged: "0.7.0", hasPreviousInstall: true,
                                         arguments: [], saved: "0.7.0:welcome")?.kind == .update)
    }

    private static func testStoredPreviewPosition() throws {
        let display = Display(id: "external",
                              bounds: CGRect(x: -1000, y: 0, width: 1000, height: 800),
                              visible: CGRect(x: -1000, y: 25, width: 1000, height: 750), scale: 2)
        let saved = Data("""
        {"sizeMode":"points","anchor":"center","customAlignment":[0.25,0.75],"widthInPoints":400,"heightInPoints":250}
        """.utf8)
        var layout = try JSONDecoder().decode(WindowLayout.self, from: saved)
        precondition(layout.frame(on: display) == CGRect(x: -850, y: 400, width: 400, height: 250))
        let encoded = try JSONEncoder().encode(layout)
        let decoded = try JSONDecoder().decode(WindowLayout.self, from: encoded)
        precondition(decoded.frame(on: display) == layout.frame(on: display))
        layout.anchor = .topRight
        precondition(layout.customAlignment == nil)
        precondition(layout.frame(on: display).maxX == display.visible.maxX)
        precondition(layout.frame(on: display).minY == display.visible.minY)
    }

    private static func testDiagnostics() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("windowdefaults-log-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        let path = dir.appendingPathComponent("events.json")
        let log = DiagnosticLog(file: path)
        let now = Date()
        log.record(.warning, .accessibility, "Access Unconfirmed", at: now)
        log.record(.warning, .accessibility, "Access Unconfirmed", at: now.addingTimeInterval(10))
        precondition(log.entries.count == 1)
        log.record(.warning, .accessibility, "Access Unconfirmed", at: now.addingTimeInterval(31))
        precondition(log.entries.count == 2)
        for index in 0..<200 {
            log.record(.info, .app, "\(index)" + String(repeating: "🟣", count: 155), at: now)
        }
        log.flushWrites()
        let size = try Data(contentsOf: path).count
        precondition(log.entries.count <= DiagnosticLog.entryLimit && size <= DiagnosticLog.byteLimit)
        precondition(log.entries.first?.message.hasPrefix("0") == false)
        let reopened = DiagnosticLog(file: path)
        precondition(reopened.entries.count == log.entries.count)
        precondition(reopened.entries.last?.message.hasPrefix("199") == true)

        let actual = dir.appendingPathComponent("WindowDefaults-actual.ips")
        let similar = dir.appendingPathComponent("WindowDefaults-fixture.ips")
        try Data(#"{"bundleID":"local.windowdefaults.app"}"#.utf8).write(to: actual)
        try Data(#"{"bundleID":"local.windowdefaults.fixture"}"#.utf8).write(to: similar)
        try Data().write(to: dir.appendingPathComponent("UnrelatedApp-actual.ips"))
        let reports = CrashReport.recent(executable: "WindowDefaults", bundleID: "local.windowdefaults.app", in: [dir])
        precondition(reports.count == 1 && reports.first?.url.lastPathComponent == actual.lastPathComponent)
    }

    private static func testPermissionRecheck() {
        var status = AccessibilityStatus()
        precondition(status.update(trusted: false, now: 0) == .checking)
        precondition(status.update(trusted: false, now: 1) == .checking)
        precondition(status.update(trusted: true, now: 1.1) == .granted)
        precondition(status.update(trusted: false, now: 2) == .checking)
        precondition(status.update(trusted: false, now: 3.4) == .unavailable)
        precondition(status.update(trusted: false, now: 3.5, userInitiated: true) == .unavailable)
        precondition(status.update(trusted: true, now: 3.6, userInitiated: true) == .granted)
        precondition(status.update(trusted: true, now: 4, userInitiated: true) == .granted)
    }

    private static func testSettingsLayout() {
        let display = Display(id: "external",
                              bounds: CGRect(x: -1920, y: -200, width: 1920, height: 1080),
                              visible: CGRect(x: -1920, y: -172, width: 1920, height: 1000), scale: 2)
        let expected = CGRect(x: -1536, y: 4, width: 1152, height: 648)
        let layout = WindowLayout.settingsDefault
        precondition(layout.frame(on: display) == expected)
        let appKitFrame = Display.flipWindowCoordinates(expected, around: 1000)
        precondition(appKitFrame == CGRect(x: -1536, y: 348, width: 1152, height: 648))
        precondition(Display.flipWindowCoordinates(appKitFrame, around: 1000) == expected)
        var small = layout
        small.widthPercent = 15
        small.heightPercent = 15
        let minimum = CGSize(width: 620, height: 448)
        let fitted = small.frame(on: display, minimum: minimum)
        precondition(fitted.size == minimum)
        precondition(fitted.midX == display.visible.midX && fitted.midY == display.visible.midY)
    }

    private static func testWindowReadiness() {
        let original = CGRect(x: 20, y: 20, width: 640, height: 480)
        let placed = CGRect(x: 400, y: 200, width: 800, height: 600)
        var pending = WindowReadiness(at: 0)
        precondition(pending.next(frame: nil, at: 0.2) == .wait)
        precondition(pending.next(frame: original, at: 0.4) == .wait)
        precondition(pending.next(frame: original, at: 0.7) == .apply)
        precondition(!pending.attempted(from: original, at: 0.7, changed: false))
        precondition(pending.next(frame: original, at: 0.9) == .wait)
        precondition(pending.next(frame: original, at: 1.1) == .apply)
        precondition(!pending.attempted(from: original, at: 1.1, changed: true))
        var manuallyMoved = pending
        precondition(manuallyMoved.next(frame: placed.offsetBy(dx: 14, dy: 0), at: 1.5) == .finish)
        precondition(pending.next(frame: original, at: 1.5) == .apply)
        precondition(pending.attempted(from: original, at: 1.5, changed: true))

        var unavailable = WindowReadiness(at: 0)
        precondition(unavailable.next(frame: nil, at: 0.4) == .wait)
        precondition(unavailable.next(frame: nil, at: 5.1) == .finish)
    }

    private static func testReleaseSelection() throws {
        let asset = UpdateRelease.Asset(name: "WindowDefaults-0.10.0.pkg", digest: "sha256:" + String(repeating: "a", count: 64))
        let release = UpdateRelease(tagName: "v0.10.0", assets: [asset])
        let incoming = try release.installer(newerThan: "0.9.0")
        precondition(incoming?.name == asset.name)
        let current = try release.installer(newerThan: "0.10.0")
        let newer = try release.installer(newerThan: "0.11.0")
        precondition(current == nil && newer == nil)
        for invalid in [
            UpdateRelease(tagName: "v0.10.0", assets: []),
            UpdateRelease(tagName: "v0.10.0", assets: [.init(name: asset.name, digest: "sha256:invalid")]),
            UpdateRelease(tagName: "v0.10.0-beta", assets: [asset])
        ] {
            do {
                _ = try invalid.installer(newerThan: "0.9.0")
                preconditionFailure("An unverifiable release was accepted")
            } catch UpdateError.invalidRelease {}
        }
    }
}
