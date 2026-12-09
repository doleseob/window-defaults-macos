import AppKit
import ApplicationServices

enum WindowAnchor: String, CaseIterable, Codable, Identifiable {
    case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight

    var id: Self { self }

    var title: String {
        switch self {
        case .topLeft: "Top Left"
        case .top: "Top Center"
        case .topRight: "Top Right"
        case .left: "Center Left"
        case .center: "Center"
        case .right: "Center Right"
        case .bottomLeft: "Bottom Left"
        case .bottom: "Bottom Center"
        case .bottomRight: "Bottom Right"
        }
    }

    var alignment: CGPoint {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 0)
        case .top: CGPoint(x: 0.5, y: 0)
        case .topRight: CGPoint(x: 1, y: 0)
        case .left: CGPoint(x: 0, y: 0.5)
        case .center: CGPoint(x: 0.5, y: 0.5)
        case .right: CGPoint(x: 1, y: 0.5)
        case .bottomLeft: CGPoint(x: 0, y: 1)
        case .bottom: CGPoint(x: 0.5, y: 1)
        case .bottomRight: CGPoint(x: 1, y: 1)
        }
    }
}

struct WindowLayout: Codable {
    enum SizeMode: String, CaseIterable, Codable {
        case proportional, pixels, points
    }

    var sizeMode: SizeMode = .proportional
    var pixelWidth = 1600
    var pixelHeight = 900
    var anchor: WindowAnchor = .center
    private var widthPercentage: Double?
    private var heightPercentage: Double?
    private var widthInPoints: Int?
    private var heightInPoints: Int?

    init(sizeMode: SizeMode = .proportional, pixelWidth: Int = 1600, pixelHeight: Int = 900,
         anchor: WindowAnchor = .center) {
        self.sizeMode = sizeMode
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.anchor = anchor
    }

    var widthPercent: Double {
        get { widthPercentage ?? 75.3 }
        set { widthPercentage = Self.validPercent(newValue, fallback: 75.3) }
    }

    var heightPercent: Double {
        get { heightPercentage ?? 82.4 }
        set { heightPercentage = Self.validPercent(newValue, fallback: 82.4) }
    }

    var pointWidth: Int {
        get { widthInPoints ?? 800 }
        set { widthInPoints = max(1, newValue) }
    }

    var pointHeight: Int {
        get { heightInPoints ?? 450 }
        set { heightInPoints = max(1, newValue) }
    }

    func requestedSize(on display: Display) -> CGSize {
        switch sizeMode {
        case .proportional:
            CGSize(width: display.bounds.width * widthPercent / 100,
                   height: display.bounds.height * heightPercent / 100)
        case .pixels:
            CGSize(width: CGFloat(max(1, pixelWidth)) / display.scale,
                   height: CGFloat(max(1, pixelHeight)) / display.scale)
        case .points:
            CGSize(width: CGFloat(pointWidth), height: CGFloat(pointHeight))
        }
    }

    func frame(on display: Display) -> CGRect {
        let size = requestedSize(on: display)
        let alignment = anchor.alignment
        let width = min(size.width, display.visible.width)
        let height = min(size.height, display.visible.height)
        return display.fit(CGRect(
            x: display.visible.minX + (display.visible.width - width) * alignment.x,
            y: display.visible.minY + (display.visible.height - height) * alignment.y,
            width: width, height: height
        ))
    }

    private static func validPercent(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? min(100, max(1, (value * 10).rounded() / 10)) : fallback
    }
}

struct WindowPlacement: Codable {
    let displayID: String
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat

    init(frame: CGRect, display: Display) {
        displayID = display.id
        x = frame.minX - display.visible.minX
        y = frame.minY - display.visible.minY
        width = frame.width
        height = frame.height
    }

    func frame(on display: Display) -> CGRect {
        display.fit(CGRect(x: display.visible.minX + x, y: display.visible.minY + y,
                           width: width, height: height))
    }
}

struct Display {
    let id: String
    let bounds: CGRect
    let visible: CGRect
    let scale: CGFloat

    static var all: [Display] {
        guard let primary = NSScreen.screens.first else { return [] }
        return NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value) else { return nil }
            func accessibilityRect(_ frame: CGRect) -> CGRect {
                CGRect(x: frame.minX, y: primary.frame.maxY - frame.maxY,
                       width: frame.width, height: frame.height)
            }
            return Display(id: CFUUIDCreateString(nil, uuid.takeRetainedValue()) as String,
                           bounds: accessibilityRect(screen.frame),
                           visible: accessibilityRect(screen.visibleFrame),
                           scale: screen.backingScaleFactor)
        }
    }

    static func containing(_ frame: CGRect, in displays: [Display]) -> Display? {
        displays.max { first, second in
            func overlap(_ display: Display) -> CGFloat {
                let intersection = display.bounds.intersection(frame)
                return intersection.isNull ? 0 : intersection.width * intersection.height
            }
            return overlap(first) < overlap(second)
        }.flatMap { $0.bounds.intersects(frame) ? $0 : nil } ?? displays.first
    }

    func fit(_ frame: CGRect) -> CGRect {
        let width = min(frame.width, visible.width)
        let height = min(frame.height, visible.height)
        func pixelAligned(_ value: CGFloat) -> CGFloat {
            (value * scale).rounded() / scale
        }
        return CGRect(x: pixelAligned(max(visible.minX, min(frame.minX, visible.maxX - width))),
                      y: pixelAligned(max(visible.minY, min(frame.minY, visible.maxY - height))),
                      width: pixelAligned(width), height: pixelAligned(height))
    }
}

enum AccessibleWindow {
    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    static func windows(of app: AXUIElement) -> [AXUIElement]? {
        attribute(app, kAXWindowsAttribute) as? [AXUIElement]
    }

    static func isStandard(_ element: AXUIElement) -> Bool {
        attribute(element, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
    }

    static func isAvailable(_ element: AXUIElement) -> Bool {
        attribute(element, kAXMinimizedAttribute) as? Bool != true &&
        attribute(element, "AXFullScreen") as? Bool != true
    }

    static func isDestroyed(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }

    static func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        standardWindow(of: app, attribute: kAXFocusedWindowAttribute)
    }

    static func preferredWindow(of app: AXUIElement) -> AXUIElement? {
        if let window = focusedWindow(of: app) ?? standardWindow(of: app, attribute: kAXMainWindowAttribute) {
            return window
        }
        return windows(of: app)?.first { isStandard($0) && isAvailable($0) }
    }

    private static func standardWindow(of app: AXUIElement, attribute name: String) -> AXUIElement? {
        guard let value = attribute(app, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        // The type ID check above verifies the Core Foundation reference.
        let window = value as! AXUIElement
        return isStandard(window) && isAvailable(window) ? window : nil
    }

    static func frame(of element: AXUIElement) -> CGRect? {
        guard let rawPosition = attribute(element, kAXPositionAttribute),
              let rawSize = attribute(element, kAXSizeAttribute),
              CFGetTypeID(rawPosition) == AXValueGetTypeID(),
              CFGetTypeID(rawSize) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(rawPosition as! AXValue, .cgPoint, &origin),
              AXValueGetValue(rawSize as! AXValue, .cgSize, &size),
              origin.x.isFinite, origin.y.isFinite,
              size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }

    static func apply(_ frame: CGRect, to element: AXUIElement) -> CGRect? {
        var origin = frame.origin
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin),
              let dimensions = AXValueCreate(.cgSize, &size),
              let initial = self.frame(of: element) else { return nil }
        if !matches(initial.origin, frame.origin) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        }
        if initial.size != frame.size {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, dimensions)
        }
        if let adjusted = self.frame(of: element), !matches(adjusted.origin, frame.origin) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        }
        return self.frame(of: element)
    }

    static func matches(_ first: CGRect, _ second: CGRect) -> Bool {
        matches(first.origin, second.origin) &&
            abs(first.width - second.width) < 0.01 && abs(first.height - second.height) < 0.01
    }

    private static func matches(_ first: CGPoint, _ second: CGPoint) -> Bool {
        abs(first.x - second.x) < 0.01 && abs(first.y - second.y) < 0.01
    }
}
