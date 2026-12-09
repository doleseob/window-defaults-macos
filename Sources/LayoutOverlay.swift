import SwiftUI

@MainActor
final class LayoutOverlay: ObservableObject {
    @Published private(set) var isVisible = false
    private var panel: PreviewPanel?
    private var content: NSHostingView<PreviewDrawing>?

    func show(frame: CGRect, accent: NSColor, label: String) {
        let panel: PreviewPanel
        if let existing = self.panel {
            panel = existing
        } else {
            panel = PreviewPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = true
            panel.level = .floating
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
            panel.isReleasedWhenClosed = false
            self.panel = panel
        }
        let drawing = PreviewDrawing(color: Color(nsColor: accent),
                                     label: frame.width > 180 && frame.height > 50 ? label : nil)
        if let content {
            content.rootView = drawing
        } else {
            let content = NSHostingView(rootView: drawing)
            panel.contentView = content
            self.content = content
        }
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        if !isVisible { isVisible = true }
    }

    func hide() {
        panel?.orderOut(nil)
        if isVisible { isVisible = false }
    }
}

private struct PreviewDrawing: View {
    let color: Color
    let label: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        shape.fill(color.opacity(0.13))
            .overlay { shape.strokeBorder(.white.opacity(0.85), lineWidth: 5) }
            .overlay { shape.strokeBorder(color, lineWidth: 3) }
            .overlay(alignment: .topLeading) {
                if let label {
                    Text(label).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 7))
                        .padding(10)
                }
            }
            .accessibilityHidden(true)
    }
}

private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
