import SwiftUI

/// AppKit exposes the segmented control's focus ring independently of keyboard focus.
struct SettingsPageSwitch: NSViewRepresentable {
    @Binding var page: SettingsPage
    let language: AppLanguage
    let accent: NSColor?

    private static let pages: [SettingsPage] = [.layouts, .settings, .general]
    private static let names = ["Layouts", "Settings Window", "General"]

    func makeCoordinator() -> Coordinator { Coordinator(page: $page) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl()
        control.segmentCount = Self.pages.count
        control.trackingMode = .selectOne
        control.focusRingType = .none
        control.cell?.focusRingType = .none
        control.target = context.coordinator
        control.action = #selector(Coordinator.selected(_:))
        for index in Self.pages.indices { control.setWidth(116, forSegment: index) }
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.page = $page
        control.setAccessibilityLabel(language.text("Settings Section"))
        for (index, key) in Self.names.enumerated() {
            let label = language.text(key)
            if control.label(forSegment: index) != label { control.setLabel(label, forSegment: index) }
        }
        if control.selectedSegmentBezelColor != accent { control.selectedSegmentBezelColor = accent }
        if let index = Self.pages.firstIndex(of: page), index != control.selectedSegment {
            control.selectedSegment = index
        }
    }

    final class Coordinator: NSObject {
        var page: Binding<SettingsPage>

        init(page: Binding<SettingsPage>) { self.page = page }

        @objc func selected(_ control: NSSegmentedControl) {
            let index = control.selectedSegment
            if SettingsPageSwitch.pages.indices.contains(index) { page.wrappedValue = SettingsPageSwitch.pages[index] }
        }
    }
}
