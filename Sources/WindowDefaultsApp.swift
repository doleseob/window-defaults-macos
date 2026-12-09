import SwiftUI
import ServiceManagement

@main
final class WindowDefaultsApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = WindowRules()
    private let shortcut = PlacementShortcut()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = WindowDefaultsApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "창 배치")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        shortcut.start { [weak self] in self?.model.applyToFocusedWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addMenuItem("창 배치 설정…", action: #selector(showSettings), to: menu)
        let automatic = addMenuItem("새 창에 자동 적용", action: #selector(toggleAutomatic), to: menu)
        automatic.state = model.enabled ? .on : .off
        if !model.hasPermission {
            addMenuItem("손쉬운 사용 권한 열기", action: #selector(requestPermission), to: menu)
        }
        menu.addItem(.separator())
        addMenuItem("창 배치 종료", action: #selector(quit), key: "q", to: menu)
    }

    @discardableResult
    private func addMenuItem(_ title: String, action: Selector, key: String = "", to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 550),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
            window.title = "창 배치 설정"
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: RuleSettings(model: model, shortcut: shortcut))
            window.setContentSize(NSSize(width: 740, height: 550))
            window.contentMinSize = NSSize(width: 680, height: 490)
            window.center()
            settingsWindow = window
        }
        model.refreshLoginStatus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleAutomatic() { model.setEnabled(!model.enabled) }
    @objc private func requestPermission() { model.requestPermission() }
    @objc private func quit() { NSApp.terminate(nil) }
}

private struct RuleSettings: View {
    @ObservedObject var model: WindowRules
    @ObservedObject var shortcut: PlacementShortcut

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Toggle("로그인 시 실행", isOn: Binding(
                    get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                    set: { model.setLaunchAtLogin($0) }
                ))
                Spacer()
                Text("활성 창 배치 적용")
                Text(PlacementShortcut.label).font(.system(.body, design: .monospaced))
            }
            if model.loginStatus == .requiresApproval {
                HStack {
                    Text("시스템 설정에서 창 배치의 로그인 항목을 허용해 주세요.")
                    Spacer()
                    Button("로그인 항목 열기") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            if let loginMessage = model.loginMessage { Text(loginMessage).foregroundStyle(.secondary) }
            if !shortcut.available {
                Text("전역 단축키를 등록할 수 없습니다. 다른 앱에서 같은 조합을 사용하는지 확인해 주세요.")
                    .foregroundStyle(.secondary)
            }
            if !model.hasPermission {
                HStack(spacing: 12) {
                    Label("창을 이동하고 크기를 바꾸려면 손쉬운 사용 권한이 필요합니다.", systemImage: "accessibility")
                    Spacer()
                    Button("권한 설정 열기") { model.requestPermission() }
                }
                .padding(12)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
            Divider()
            HSplitView {
                VStack(alignment: .leading, spacing: 8) {
                    List(selection: $model.selection) {
                        Label("기본 설정", systemImage: "slider.horizontal.3").tag("")
                        Section("지정한 앱") {
                            ForEach(model.rules) { rule in
                                Label(rule.name, systemImage: "app").tag(rule.id)
                            }
                        }
                    }
                    HStack {
                        Menu {
                            Button("응용 프로그램에서 선택…") {
                                if let id = model.addApp() { model.selection = id }
                            }
                            let running = model.runningApps
                            if !running.isEmpty {
                                Divider()
                                ForEach(running, id: \.processIdentifier) { app in
                                    if let id = app.bundleIdentifier {
                                        Button(app.localizedName ?? id) {
                                            model.add(id: id, name: app.localizedName ?? id)
                                            model.selection = id
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("앱 추가", systemImage: "plus")
                        }
                        if let selection = model.selection, !selection.isEmpty {
                            Button {
                                model.remove(selection)
                                model.selection = ""
                            } label: {
                                Image(systemName: "minus").accessibilityLabel("선택한 앱 삭제")
                            }
                            .help("선택한 앱 삭제")
                        }
                    }
                    .padding(.leading, 8)
                }
                .frame(minWidth: 195, idealWidth: 210, maxWidth: 280, maxHeight: .infinity)

                ScrollView {
                    Group {
                        if let rule = model.rules.first(where: { $0.id == model.selection }) {
                            ruleDetails(rule)
                        } else {
                            defaultDetails
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(20)
                }
                .frame(minWidth: 390)
            }
        }
        .padding(16)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshLoginStatus()
        }
    }

    private var defaultDetails: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("기본 설정").font(.title2.weight(.semibold))
            Text("새로 추가한 앱과 ‘기본 설정 사용’을 선택한 앱에 적용합니다.")
                .foregroundStyle(.secondary)
            layoutEditor(Binding(get: { model.defaultLayout }, set: { model.setDefaultLayout($0) }))
            Button("초기값으로 복원") { model.setDefaultLayout(WindowLayout()) }
        }
    }

    private func ruleDetails(_ rule: WindowRule) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(rule.name).font(.title2.weight(.semibold))
            Picker("창 배치", selection: Binding(
                get: { rule.placement != nil ? RuleMode.captured : rule.layout != nil ? .custom : .inherited },
                set: { mode in
                    switch mode {
                    case .inherited: model.setLayout(nil, for: rule.id)
                    case .custom: model.setLayout(rule.layout ?? model.defaultLayout, for: rule.id)
                    case .captured: model.capture(rule.id)
                    }
                }
            )) {
                Text("기본 설정 사용").tag(RuleMode.inherited)
                Text("이 앱에 직접 지정").tag(RuleMode.custom)
                if rule.placement != nil { Text("저장한 창 사용").tag(RuleMode.captured) }
            }

            if rule.layout != nil {
                layoutEditor(Binding(
                    get: { model.rules.first(where: { $0.id == rule.id })?.layout ?? model.defaultLayout },
                    set: { model.setLayout($0, for: rule.id) }
                ))
            } else if let placement = rule.placement {
                Text("저장한 크기 \(Int(placement.width)) × \(Int(placement.height)) pt · 위치 \(Int(placement.x)), \(Int(placement.y)) pt")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("현재 창 배치 저장") { model.capture(rule.id) }
                Button("지금 적용") {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    model.applyNow(rule.id)
                }
            }
            .disabled(!model.hasPermission)
            if let message = model.messages[rule.id] { Text(message).foregroundStyle(.secondary) }
        }
    }

    private func layoutEditor(_ layout: Binding<WindowLayout>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("창 크기", selection: layout.sizeMode) {
                Text("화면 비율").tag(WindowLayout.SizeMode.proportional)
                Text("픽셀 직접 지정").tag(WindowLayout.SizeMode.pixels)
            }
            if layout.wrappedValue.sizeMode == .pixels {
                HStack {
                    TextField("가로", value: positivePixels(layout.pixelWidth), format: .number.grouping(.never))
                    Text("×")
                    TextField("세로", value: positivePixels(layout.pixelHeight), format: .number.grouping(.never))
                    Text("px")
                }
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                Text("창이 열리는 화면의 배율을 사용합니다. 입력 후 Return으로 저장합니다.")
                    .foregroundStyle(.secondary)
            } else {
                Text("화면의 가로 약 75%, 세로 약 82%를 사용합니다.")
                    .foregroundStyle(.secondary)
            }
            Picker("화면 기준점", selection: layout.anchor) {
                ForEach(WindowAnchor.allCases) { anchor in Text(anchor.title).tag(anchor) }
            }
            Text("메뉴 막대와 Dock을 제외한 영역을 기준으로 배치합니다.")
                .foregroundStyle(.secondary)
        }
    }

    private func positivePixels(_ value: Binding<Int>) -> Binding<Int> {
        Binding(get: { value.wrappedValue }, set: { value.wrappedValue = max(1, $0) })
    }

    private enum RuleMode: Hashable { case inherited, custom, captured }
}
