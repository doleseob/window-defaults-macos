import AppKit
import Carbon
import Combine

@MainActor
final class LayoutOverlay: ObservableObject {
    @Published private(set) var isVisible = false
    var targetDisplay: Display?

    private struct Request {
        let frame: CGRect
        let accent: NSColor
        let label: String
        let exitHint: String
        let visibleBounds: CGRect?
    }

    private var panel: PreviewPanel?
    private var drawing: PreviewDrawingView?
    private var keyMonitor: Any?
    private var request: Request?
    private var clearInputArea: CGRect?

    func show(frame: CGRect, accent: NSColor, label: String, exitHint: String, visibleBounds: CGRect? = nil) {
        request = Request(frame: frame, accent: accent, label: label,
                          exitHint: exitHint, visibleBounds: visibleBounds)
        let panel = panel ?? makePanel()
        redraw()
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

    func setClearInputArea(_ rect: CGRect?) {
        guard clearInputArea != rect else { return }
        clearInputArea = rect
        if isVisible { redraw() }
    }

    func hide() {
        panel?.orderOut(nil)
        targetDisplay = nil
        request = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if isVisible { isVisible = false }
    }

    private func redraw() {
        guard let panel, let drawing, let request else { return }
        let enclosing = drawing.update(outline: request.frame, clearInputArea: clearInputArea,
                                       accent: request.accent, label: request.label,
                                       exitHint: request.exitHint, visibleBounds: request.visibleBounds)
        if panel.frame != enclosing { panel.setFrame(enclosing, display: false) }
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
        let sizeBadge: CGRect
        let exitBadge: CGRect
        let clearInputArea: CGRect?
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
        .font: NSFont.systemFont(ofSize: 21, weight: .semibold),
        .foregroundColor: NSColor.white
    ]

    func update(outline: CGRect, clearInputArea: CGRect?, accent: NSColor, label: String,
                exitHint: String, visibleBounds: CGRect?) -> CGRect {
        let size = Self.badgeSize(label, style: Self.labelStyle, horizontal: 22, vertical: 12)
        let exitSize = Self.badgeSize(exitHint, style: Self.hintStyle, horizontal: 30, vertical: 16)
        let sizeOrigin: CGPoint
        if outline.width >= size.width + 20 && outline.height >= size.height + 20 {
            sizeOrigin = CGPoint(x: outline.minX + 10, y: outline.maxY - size.height - 10)
        } else {
            let above = outline.maxY + 6
            let y = visibleBounds.map { above + size.height <= $0.maxY } ?? true ? above : outline.minY - size.height - 6
            sizeOrigin = CGPoint(x: outline.minX, y: y)
        }
        let sizeBadge = Self.constrain(CGRect(origin: sizeOrigin, size: size), to: visibleBounds)
        let exitBadge = Self.centeredBadge(size: exitSize, in: outline,
                                          avoiding: [sizeBadge, clearInputArea].compactMap { $0 },
                                          visibleBounds: visibleBounds)
        let combined = outline.union(sizeBadge).union(exitBadge).integral
        func local(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -combined.minX, dy: -combined.minY) }
        let content = Drawing(outline: local(outline), sizeBadge: local(sizeBadge), exitBadge: local(exitBadge),
                              clearInputArea: clearInputArea.map(local), accent: accent, label: label, exitHint: exitHint)
        if drawing != content {
            drawing = content
            needsDisplay = true
        }
        return combined
    }

    static func centeredBadge(size: CGSize, in outline: CGRect, avoiding obstacles: [CGRect],
                              visibleBounds: CGRect?) -> CGRect {
        let preferred = CGRect(x: outline.midX - size.width / 2, y: outline.midY - size.height / 2,
                               width: size.width, height: size.height)
        let inside = [preferred.minY] + obstacles.flatMap { [$0.minY - size.height - 8, $0.maxY + 8] }
        for y in inside.sorted(by: { abs($0 - preferred.minY) < abs($1 - preferred.minY) }) {
            let candidate = CGRect(x: preferred.minX, y: y, width: size.width, height: size.height)
            if outline.contains(candidate), !obstacles.contains(where: { $0.intersects(candidate) }) { return candidate }
        }
        for y in [outline.midY - size.height / 2, outline.minY - size.height - 6, outline.maxY + 6] {
            let candidate = constrain(CGRect(x: preferred.minX, y: y, width: size.width, height: size.height), to: visibleBounds)
            if !obstacles.contains(where: { $0.intersects(candidate) }) { return candidate }
        }
        return constrain(preferred, to: visibleBounds)
    }

    private static func constrain(_ rect: CGRect, to bounds: CGRect?) -> CGRect {
        guard let bounds else { return rect }
        return CGRect(x: max(bounds.minX, min(rect.minX, bounds.maxX - rect.width)),
                      y: max(bounds.minY, min(rect.minY, bounds.maxY - rect.height)),
                      width: rect.width, height: rect.height)
    }

    private static func badgeSize(_ text: String, style: [NSAttributedString.Key: Any],
                                  horizontal: CGFloat, vertical: CGFloat) -> CGSize {
        let measured = (text as NSString).size(withAttributes: style)
        return CGSize(width: measured.width.rounded(.up) + horizontal, height: measured.height.rounded(.up) + vertical)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let drawing else { return }
        NSGraphicsContext.saveGraphicsState()
        if let clear = drawing.clearInputArea {
            let clip = NSBezierPath(rect: bounds)
            clip.appendRoundedRect(clear, xRadius: 7, yRadius: 7)
            clip.windingRule = .evenOdd
            clip.addClip()
        }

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

        Self.drawBadge(drawing.label, style: Self.labelStyle, frame: drawing.sizeBadge, opacity: 0.93)
        Self.drawBadge(drawing.exitHint, style: Self.hintStyle, frame: drawing.exitBadge, opacity: 0.79)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawBadge(_ text: String, style: [NSAttributedString.Key: Any],
                                  frame: CGRect, opacity: CGFloat) {
        NSColor(white: 0.08, alpha: opacity).setFill()
        NSBezierPath(roundedRect: frame, xRadius: 7, yRadius: 7).fill()
        let label = NSAttributedString(string: text, attributes: style)
        let size = label.size()
        label.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }
}

private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
