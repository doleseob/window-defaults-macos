import SwiftUI

struct LayoutEditor: View {
    @ObservedObject var model: WindowRules
    @Binding var layout: WindowLayout
    var appID: String?
    var minimum: CGSize = .zero

    @StateObject private var overlay = LayoutOverlay()
    @Environment(\.colorScheme) private var scheme
    private var palette: SettingsPalette { model.theme.palette(for: scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(tr("Window Size"), selection: $layout.sizeMode) {
                Text(tr("Screen Percentage")).tag(WindowLayout.SizeMode.proportional)
                Text(tr("Points (pt)")).tag(WindowLayout.SizeMode.points)
            }
            .fixedSize()
            if layout.sizeMode == .proportional {
                dimensions("%", width: $layout.widthPercent, height: $layout.heightPercent, decimals: 1)
                if overlay.isVisible {
                    HStack(spacing: 16) {
                        Slider(value: $layout.widthPercent, in: 1...100, step: 0.1) { Text(tr("Width")) }
                        Slider(value: $layout.heightPercent, in: 1...100, step: 0.1) { Text(tr("Height")) }
                    }
                    .frame(maxWidth: 470)
                }
            } else {
                dimensions("pt", width: $layout.pointWidth, height: $layout.pointHeight, decimals: 2)
            }
            Text(tr("Screen Anchor")).font(SettingsTypeface.font(model.language, size: 14, strong: true))
            HStack(alignment: .center, spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 5), count: 3), spacing: 5) {
                    ForEach(WindowAnchor.allCases) { anchor in
                        let selected = layout.anchor == anchor
                        Button { layout.anchor = anchor } label: {
                            Image(systemName: selected ? "circle.inset.filled" : "circle")
                                .frame(width: 32, height: 27)
                                .background(selected ? palette.selection : palette.surface,
                                            in: RoundedRectangle(cornerRadius: 5))
                                .foregroundStyle(selected ? palette.action : Color.secondary)
                                .accessibilityLabel(tr(anchor.title))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                        .buttonStyle(.plain)
                        .help(tr(anchor.title))
                    }
                }
                .frame(width: 110)
                .padding(7)
                .background(palette.sidebar, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr(layout.anchor.title))
                    Text(tr("Anchors use the available area beside the menu bar and Dock."))
                        .foregroundStyle(.secondary)
                }
            }
            Button(tr(overlay.isVisible ? "Hide Display Preview" : "Preview on Display")) {
                if overlay.isVisible {
                    overlay.hide()
                } else {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    showPreview()
                }
            }
        }
        .onChange(of: layout) { _ in refreshPreview() }
        .onChange(of: model.theme) { _ in refreshPreview() }
        .onChange(of: model.language) { _ in refreshPreview() }
        .onChange(of: scheme) { _ in refreshPreview() }
        .onDisappear { overlay.hide() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { notice in
            if notice.object is SettingsWindow { refreshPreview() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notice in
            if notice.object is SettingsWindow { overlay.hide() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { notice in
            if notice.object is SettingsWindow { overlay.hide() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            overlay.hide()
        }
    }

    private func refreshPreview() {
        if overlay.isVisible { showPreview() }
    }

    private func showPreview() {
        guard let display = model.previewDisplay(for: appID, from: (NSApp.keyWindow as? SettingsWindow)?.frame) else { return }
        let frame = layout.frame(on: display, minimum: minimum)
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).locale(model.language.locale)
        let label = model.language.format("Preview · %@ × %@ pt", format.format(Double(frame.width)), format.format(Double(frame.height)))
        overlay.show(frame: Display.convertWindowCoordinates(frame), accent: palette.actionColor, label: label)
    }

    private func dimensions(_ unit: String, width: Binding<Double>, height: Binding<Double>, decimals: Int) -> some View {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...decimals)).locale(model.language.locale)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            LabeledContent(tr("Width")) { TextField(tr("Width"), value: width, format: format).labelsHidden() }
            LabeledContent(tr("Height")) { TextField(tr("Height"), value: height, format: format).labelsHidden() }
            Text(unit).foregroundStyle(.secondary)
        }
        .textFieldStyle(.roundedBorder)
        .frame(maxWidth: 340)
        .help(tr("Press Return to save the value."))
    }

    private func tr(_ key: String) -> String { model.language.text(key) }
}
