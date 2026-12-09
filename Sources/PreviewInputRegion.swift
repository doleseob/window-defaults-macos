import SwiftUI

/// Tracks the real AppKit bounds of the dimension editor so the overlay can leave it clear.
struct PreviewInputRegion: NSViewRepresentable {
    let overlay: LayoutOverlay

    func makeNSView(context: Context) -> RegionView {
        let view = RegionView()
        view.overlay = overlay
        return view
    }

    func updateNSView(_ view: RegionView, context: Context) {
        view.overlay = overlay
        view.reportRegion()
    }

    final class RegionView: NSView {
        weak var overlay: LayoutOverlay?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            if let window {
                let notifications = NotificationCenter.default
                for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                    notifications.addObserver(self, selector: #selector(geometryChanged), name: name, object: window)
                }
                if let clip = enclosingScrollView?.contentView {
                    clip.postsBoundsChangedNotifications = true
                    notifications.addObserver(self, selector: #selector(geometryChanged),
                                              name: NSView.boundsDidChangeNotification, object: clip)
                }
            }
            reportRegion()
        }

        override func layout() {
            super.layout()
            reportRegion()
        }

        @objc private func geometryChanged() { reportRegion() }

        func reportRegion() {
            let visibleInput = visibleRect.intersection(bounds)
            guard let window, !visibleInput.isEmpty, !isHiddenOrHasHiddenAncestor else {
                overlay?.setClearInputArea(nil)
                return
            }
            overlay?.setClearInputArea(window.convertToScreen(convert(visibleInput, to: nil)).insetBy(dx: -2, dy: -2))
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
