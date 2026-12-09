import SwiftUI

struct LayoutEditor: View {
    @ObservedObject var model: WindowRules
    @Binding var layout: WindowLayout
    var appID: String?
    var minimum: CGSize = .zero

    @StateObject private var overlay = LayoutOverlay()
    @Environment(\.colorScheme) private var scheme
    private var palette: SettingsPalette { model.theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(tr("Window Size"), selection: $layout.sizeMode) {
                Text(tr("Screen Percentage")).tag(WindowLayout.SizeMode.proportional)
                Text(tr("Points (pt)")).tag(WindowLayout.SizeMode.points)
            }
            .fixedSize()
            Text(tr("Enter Dimensions")).font(SettingsTypeface.font(model.language, size: 13, strong: true))
            if layout.sizeMode == .proportional {
                dimensions("%", width: $layout.widthPercent, height: $layout.heightPercent, decimals: 1)
                if overlay.isVisible {
                    Text(tr("Adjust with Sliders")).font(SettingsTypeface.font(model.language, size: 13, strong: true))
                    HStack(spacing: 16) {
                        Slider(value: $layout.widthPercent, in: 1...100, step: 0.1) { Text(tr("Width")) }
                            .help(tr("Drag to adjust width."))
                        Slider(value: $layout.heightPercent, in: 1...100, step: 0.1) { Text(tr("Height")) }
                            .help(tr("Drag to adjust height."))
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
                        let selected = layout.customAlignment == nil && layout.anchor == anchor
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
                    Text(tr(layout.customAlignment == nil ? layout.anchor.title : "Custom Position"))
                    Text(tr(layout.customAlignment == nil ? "Anchors use the available area beside the menu bar and Dock."
                            : "Choose a screen anchor to reset the custom position."))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Button(tr(overlay.isVisible ? "Hide Display Preview" : "Preview on Display")) {
                    if overlay.isVisible {
                        overlay.hide()
                    } else {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                        showPreview()
                    }
                }
                if overlay.isVisible {
                    Text("Esc").font(.system(.caption, design: .monospaced))
                        .padding(.horizontal, 5).padding(.vertical, 3)
                        .background(palette.sidebar, in: RoundedRectangle(cornerRadius: 4))
                        .help(tr("Press Esc to close the preview."))
                    Toggle(tr("Edit on Display"), isOn: Binding(
                        get: { overlay.isEditing }, set: { setEditing($0) }
                    ))
                }
            }
            if overlay.isVisible {
                Text(tr(overlay.isEditing
                        ? "Drag the top handle to move and a corner to resize. Release to update the fields."
                        : layout.sizeMode == .proportional
                            ? "Drag the sliders or enter a number and press Return. Press Esc to close."
                            : "Enter a number and press Return. Press Esc to close."))
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: layout) { _ in refreshPreview() }
        .onChange(of: model.theme) { _ in refreshPreview() }
        .onChange(of: model.language) { _ in refreshPreview() }
        .onChange(of: scheme) { _ in refreshPreview() }
        .onChange(of: overlay.isVisible) { visible in if !visible { model.flushLayoutChanges() } }
        .onDisappear { overlay.hide(); model.flushLayoutChanges() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { notice in
            if notice.object is SettingsWindow { refreshPreviewTarget() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            refreshPreviewTarget()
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
        if overlay.targetDisplay == nil {
            overlay.targetDisplay = model.previewDisplay(for: appID, from: (NSApp.keyWindow as? SettingsWindow)?.frame)
        }
        guard let display = overlay.targetDisplay else { return }
        let frame = layout.frame(on: display, minimum: minimum)
        overlay.show(frame: Display.convertWindowCoordinates(frame), accent: palette.actionColor,
                     label: Self.label(frame.size, language: model.language))
    }

    private func refreshPreviewTarget() {
        guard overlay.isVisible else { return }
        if overlay.isEditing { overlay.stopEditing() }
        overlay.targetDisplay = nil
        showPreview()
    }

    private func setEditing(_ enabled: Bool) {
        guard enabled, let display = overlay.targetDisplay else {
            overlay.stopEditing()
            return
        }
        let language = model.language
        let layoutBinding = $layout
        let minSize = minimum
        overlay.startEditing(bounds: Display.convertWindowCoordinates(display.visible), minimum: minSize,
                             move: tr("Move Preview"), resize: tr("Resize Preview"),
                             labels: { Self.label($0, language: language) }) { frame, resized in
            var updated = layoutBinding.wrappedValue
            updated.setFromPreview(Display.convertWindowCoordinates(frame), on: display,
                                   minimum: minSize, resized: resized)
            layoutBinding.wrappedValue = updated
        }
    }

    private static func label(_ size: CGSize, language: AppLanguage) -> String {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).locale(language.locale)
        return language.format("Preview · %@ × %@ pt", format.format(Double(size.width)), format.format(Double(size.height)))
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
