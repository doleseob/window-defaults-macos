import AppKit
import Carbon
import Combine

@MainActor
final class LayoutOverlay: ObservableObject {
    @Published private(set) var isVisible = false
    var targetDisplay: Display?

    private var panel: PreviewPanel?
    private var drawing: PreviewDrawingView?
    private var keyMonitor: Any?

    func show(frame: CGRect, accent: NSColor, label: String, exitHint: String, visibleBounds: CGRect? = nil) {
        let panel = panel ?? makePanel()
        guard let drawing else { return }
        let enclosing = drawing.update(outline: frame, accent: accent, label: label,
                                       exitHint: exitHint, visibleBounds: visibleBounds)
        if panel.frame != enclosing { panel.setFrame(enclosing, display: false) }
        guard !isVisible else { return }

        panel.orderFrontRegardless()
        isVisible = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == UInt16(kVK_Escape),
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return event }
            self?.hide()
            return nil
        }
    }

    func hide() {
        panel?.orderOut(nil)
        targetDisplay = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if isVisible { isVisible = false }
    }

    private func makePanel() -> PreviewPanel {
        let panel = PreviewPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = true
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let drawing = PreviewDrawingView()
        drawing.setAccessibilityElement(false)
        panel.contentView = drawing
        self.drawing = drawing
        self.panel = panel
        return panel
    }
}

private final class PreviewDrawingView: NSView {
    private struct Drawing: Equatable {
        let outline: CGRect
        let badge: CGRect
        let accent: NSColor
        let label: String
        let exitHint: String
    }

    private var drawing: Drawing?
    private static let labelStyle: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
        .foregroundColor: NSColor.white
    ]
    private static let hintStyle: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.85)
    ]

    func update(outline: CGRect, accent: NSColor, label: String, exitHint: String, visibleBounds: CGRect?) -> CGRect {
        let size = Self.badgeSize(label: label, exitHint: exitHint)
        var badge = CGRect(x: outline.minX + 10, y: outline.maxY - size.height - 10,
                           width: size.width, height: size.height)
        if outline.width < size.width + 20 || outline.height < size.height + 20 {
            badge.origin = CGPoint(x: outline.minX, y: outline.maxY + 5)
            if let visibleBounds, badge.maxY > visibleBounds.maxY {
                badge.origin.y = outline.minY - size.height - 5
            }
        }
        if let visibleBounds {
            badge.origin.x = max(visibleBounds.minX, min(badge.minX, visibleBounds.maxX - badge.width))
            badge.origin.y = max(visibleBounds.minY, min(badge.minY, visibleBounds.maxY - badge.height))
        }
        let combined = outline.union(badge).integral
        let content = Drawing(outline: outline.offsetBy(dx: -combined.minX, dy: -combined.minY),
                              badge: badge.offsetBy(dx: -combined.minX, dy: -combined.minY),
                              accent: accent, label: label, exitHint: exitHint)
        if drawing != content {
            drawing = content
            needsDisplay = true
        }
        return combined
    }

    private static func badgeSize(label: String, exitHint: String) -> CGSize {
        let titleSize = (label as NSString).size(withAttributes: labelStyle)
        let hintSize = (exitHint as NSString).size(withAttributes: hintStyle)
        return CGSize(width: max(titleSize.width, hintSize.width).rounded(.up) + 22,
                      height: (titleSize.height + hintSize.height).rounded(.up) + 14)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let drawing else { return }
        let edge = min(drawing.outline.width, drawing.outline.height)
        let inset = min(2, edge / 4)
        let rect = drawing.outline.insetBy(dx: inset, dy: inset)
        let radius = min(8, edge / 4)
        let outline = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        NSColor.black.withAlphaComponent(0.20).setFill()
        outline.fill()
        drawing.accent.withAlphaComponent(0.32).setFill()
        outline.fill()
        NSColor.white.withAlphaComponent(0.90).setStroke()
        outline.lineWidth = min(4, edge)
        outline.stroke()
        drawing.accent.setStroke()
        outline.lineWidth = min(2, edge)
        outline.stroke()

        NSColor(white: 0.08, alpha: 0.93).setFill()
        NSBezierPath(roundedRect: drawing.badge, xRadius: 7, yRadius: 7).fill()
        let hint = NSAttributedString(string: drawing.exitHint, attributes: Self.hintStyle)
        let x = drawing.badge.minX + 11
        let y = drawing.badge.minY + 6
        hint.draw(at: CGPoint(x: x, y: y))
        NSAttributedString(string: drawing.label, attributes: Self.labelStyle)
            .draw(at: CGPoint(x: x, y: y + hint.size().height + 2))
    }
}

private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
