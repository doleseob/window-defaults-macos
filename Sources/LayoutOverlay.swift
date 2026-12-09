import AppKit
import Carbon
import Combine

@MainActor
final class LayoutOverlay: ObservableObject {
    @Published private(set) var isVisible = false
    @Published private(set) var isEditing = false
    var targetDisplay: Display?

    private struct Drawing: Equatable {
        let frame: CGRect
        let accent: NSColor
        let label: String
    }

    private struct Editing {
        let bounds: CGRect
        let minimum: CGSize
        let labels: (CGSize) -> String
        let commit: (CGRect, Bool) -> Void
    }

    private struct Drag {
        let handle: PreviewHandle
        let initialFrame: CGRect
        let initialMouse: CGPoint
    }

    private var panel: PreviewPanel?
    private var drawingView: PreviewDrawingView?
    private var handles: [PreviewHandle: PreviewPanel] = [:]
    private var editing: Editing?
    private var drag: Drag?
    private var keyMonitor: Any?
    private var displayed: Drawing?
    private var queued: Drawing?
    private var scheduled: DispatchWorkItem?
    private var lastDrawnAt: TimeInterval = 0
    private let updateInterval: TimeInterval = 1 / 60

    func show(frame: CGRect, accent: NSColor, label: String) {
        guard drag == nil else { return }
        enqueue(Drawing(frame: frame, accent: accent, label: label), immediate: !isVisible)
        if isVisible { return }

        isVisible = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == UInt16(kVK_Escape),
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return event }
            self?.hide()
            return nil
        }
    }

    func startEditing(bounds: CGRect, minimum: CGSize, move: String, resize: String,
                      labels: @escaping (CGSize) -> String, commit: @escaping (CGRect, Bool) -> Void) {
        guard isVisible else { return }
        editing = Editing(bounds: bounds, minimum: minimum, labels: labels, commit: commit)
        isEditing = true
        for handle in PreviewHandle.allCases {
            let panel = handles[handle] ?? makeHandle(handle)
            panel.contentView?.setAccessibilityLabel(handle.resizes ? resize : move)
            (panel.contentView as? PreviewHandleView)?.toolTip = handle.resizes ? resize : move
            handles[handle] = panel
        }
        if let displayed {
            enqueue(displayed, immediate: true)
            positionHandles(around: displayed.frame, accent: displayed.accent, show: true)
        }
    }

    func stopEditing() {
        drag = nil
        editing = nil
        isEditing = false
        handles.values.forEach { $0.orderOut(nil) }
        if let displayed { enqueue(displayed, immediate: true) }
    }

    func hide() {
        scheduled?.cancel()
        scheduled = nil
        queued = nil
        displayed = nil
        drag = nil
        editing = nil
        targetDisplay = nil
        panel?.orderOut(nil)
        handles.values.forEach { $0.orderOut(nil) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if isEditing { isEditing = false }
        if isVisible { isVisible = false }
    }

    private func enqueue(_ drawing: Drawing, immediate: Bool) {
        queued = drawing
        let remaining = updateInterval - (ProcessInfo.processInfo.systemUptime - lastDrawnAt)
        if immediate || remaining <= 0 {
            scheduled?.cancel()
            drawQueued()
        } else if scheduled == nil {
            let task = DispatchWorkItem { [weak self] in self?.drawQueued() }
            scheduled = task
            DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: task)
        }
    }

    private func drawQueued() {
        scheduled = nil
        guard let next = queued else { return }
        queued = nil
        let old = displayed
        let panel = panel ?? makeOutline()
        let editingChanged = drawingView?.editing != isEditing
        guard old != next || editingChanged else { return }
        displayed = next
        lastDrawnAt = ProcessInfo.processInfo.systemUptime
        if panel.frame != next.frame { panel.setFrame(next.frame, display: false) }
        let label = drag != nil ? editing?.labels(next.frame.size) ?? next.label : next.label
        drawingView?.update(accent: next.accent, label: label, editing: isEditing)
        if !panel.isVisible { panel.orderFrontRegardless() }
        if isEditing { positionHandles(around: next.frame, accent: next.accent, show: false) }
    }

    private func makePanel(interactive: Bool) -> PreviewPanel {
        let panel = PreviewPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = !interactive
        panel.hidesOnDeactivate = true
        panel.level = interactive ? NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1) : .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        return panel
    }

    private func makeOutline() -> PreviewPanel {
        let panel = makePanel(interactive: false)
        let view = PreviewDrawingView()
        view.setAccessibilityElement(false)
        panel.contentView = view
        self.panel = panel
        drawingView = view
        return panel
    }

    private func makeHandle(_ handle: PreviewHandle) -> PreviewPanel {
        let panel = makePanel(interactive: true)
        let view = PreviewHandleView(handle: handle)
        view.began = { [weak self] position in self?.beginDrag(handle, at: position) }
        view.moved = { [weak self] position in self?.moveDrag(to: position, finished: false) }
        view.ended = { [weak self] position in self?.moveDrag(to: position, finished: true) }
        panel.contentView = view
        return panel
    }

    private func positionHandles(around frame: CGRect, accent: NSColor, show: Bool) {
        for (handle, panel) in handles {
            let size = handle.resizes ? CGSize(width: 19, height: 19) : CGSize(width: 62, height: 24)
            let point: CGPoint
            switch handle {
            case .move: point = CGPoint(x: frame.midX, y: frame.maxY - 16)
            case .topLeft: point = CGPoint(x: frame.minX + 9, y: frame.maxY - 9)
            case .topRight: point = CGPoint(x: frame.maxX - 9, y: frame.maxY - 9)
            case .bottomLeft: point = CGPoint(x: frame.minX + 9, y: frame.minY + 9)
            case .bottomRight: point = CGPoint(x: frame.maxX - 9, y: frame.minY + 9)
            }
            let target = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                width: size.width, height: size.height)
            if panel.frame != target { panel.setFrame(target, display: false) }
            (panel.contentView as? PreviewHandleView)?.setAccent(accent)
            if show && !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    private func beginDrag(_ handle: PreviewHandle, at position: CGPoint) {
        guard let rendered = displayed, editing != nil else { return }
        drag = Drag(handle: handle, initialFrame: rendered.frame, initialMouse: position)
    }

    private func moveDrag(to position: CGPoint, finished: Bool) {
        guard let drag, let editing, let accent = displayed?.accent else { return }
        let distance = CGSize(width: position.x - drag.initialMouse.x, height: position.y - drag.initialMouse.y)
        let frame = drag.handle.frame(from: drag.initialFrame, translation: distance,
                                      within: editing.bounds, minimum: editing.minimum)
        enqueue(Drawing(frame: frame, accent: accent, label: finished ? editing.labels(frame.size) : ""),
                immediate: finished)
        if finished {
            self.drag = nil
            if frame != drag.initialFrame { editing.commit(frame, drag.handle.resizes) }
        }
    }
}

private final class PreviewDrawingView: NSView {
    private var accent = NSColor.controlAccentColor
    private var label = ""
    private(set) var editing = false

    func update(accent: NSColor, label: String, editing: Bool) {
        self.accent = accent
        self.label = label
        self.editing = editing
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 2.5, dy: 2.5), xRadius: 7, yRadius: 7)
        accent.withAlphaComponent(0.04).setFill()
        outline.fill()
        NSColor.white.withAlphaComponent(0.85).setStroke()
        outline.lineWidth = 5
        outline.stroke()
        accent.setStroke()
        outline.lineWidth = 2.5
        outline.stroke()

        guard bounds.width > 185, bounds.height > 50 else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let text = NSAttributedString(string: label, attributes: attributes)
        let size = text.size()
        let capsule = CGRect(x: 13, y: editing ? 13 : bounds.maxY - size.height - 23,
                             width: size.width + 20, height: size.height + 10)
        NSColor.black.withAlphaComponent(0.78).setFill()
        NSBezierPath(roundedRect: capsule, xRadius: 6, yRadius: 6).fill()
        text.draw(at: CGPoint(x: capsule.minX + 10, y: capsule.minY + 5))
    }
}

private final class PreviewHandleView: NSView {
    let handle: PreviewHandle
    var began: ((CGPoint) -> Void)?
    var moved: ((CGPoint) -> Void)?
    var ended: ((CGPoint) -> Void)?
    private var accent = NSColor.controlAccentColor

    init(handle: PreviewHandle) {
        self.handle = handle
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.handle)
    }

    required init?(coder: NSCoder) { nil }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch handle {
        case .move: cursor = .openHand
        case .topLeft:
            if #available(macOS 15.0, *) { cursor = .frameResize(position: .topLeft, directions: .all) }
            else { cursor = .crosshair }
        case .topRight:
            if #available(macOS 15.0, *) { cursor = .frameResize(position: .topRight, directions: .all) }
            else { cursor = .crosshair }
        case .bottomLeft:
            if #available(macOS 15.0, *) { cursor = .frameResize(position: .bottomLeft, directions: .all) }
            else { cursor = .crosshair }
        case .bottomRight:
            if #available(macOS 15.0, *) { cursor = .frameResize(position: .bottomRight, directions: .all) }
            else { cursor = .crosshair }
        }
        addCursorRect(bounds, cursor: cursor)
    }

    func setAccent(_ value: NSColor) {
        guard accent != value else { return }
        accent = value
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5),
                                 xRadius: handle.resizes ? 4 : 7, yRadius: handle.resizes ? 4 : 7)
        accent.setFill()
        shape.fill()
        NSColor.white.setStroke()
        shape.lineWidth = 1.7
        shape.stroke()
        if handle == .move {
            let grip = NSBezierPath()
            for offset in [-2.5, 2.5] {
                grip.move(to: CGPoint(x: bounds.midX - 12, y: bounds.midY + offset))
                grip.line(to: CGPoint(x: bounds.midX + 12, y: bounds.midY + offset))
            }
            grip.lineWidth = 1.5
            grip.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) { began?(NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { moved?(NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { ended?(NSEvent.mouseLocation) }
}

private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
