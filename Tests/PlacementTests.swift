import CoreGraphics
import Foundation

@main
enum PlacementTests {
    static func main() throws {
        let retina = Display(id: "retina",
                             bounds: CGRect(x: 0, y: 0, width: 1440, height: 900),
                             visible: CGRect(x: 0, y: 24, width: 1440, height: 820), scale: 2)
        let external = Display(id: "external",
                               bounds: CGRect(x: -1920, y: -120, width: 1920, height: 1080),
                               visible: CGRect(x: -1920, y: -96, width: 1920, height: 1056), scale: 1)
        let pixelLayout = WindowLayout(sizeMode: .pixels, pixelWidth: 1601, pixelHeight: 900, anchor: .bottomRight)
        precondition(pixelLayout.frame(on: retina) == CGRect(x: 639.5, y: 394, width: 800.5, height: 450))
        precondition(pixelLayout.frame(on: external) == CGRect(x: -1601, y: 60, width: 1601, height: 900))

        let expectedOrigins = [
            CGPoint(x: 0, y: 24), CGPoint(x: 320, y: 24), CGPoint(x: 640, y: 24),
            CGPoint(x: 0, y: 209), CGPoint(x: 320, y: 209), CGPoint(x: 640, y: 209),
            CGPoint(x: 0, y: 394), CGPoint(x: 320, y: 394), CGPoint(x: 640, y: 394)
        ]
        for (anchor, origin) in zip(WindowAnchor.allCases, expectedOrigins) {
            let layout = WindowLayout(sizeMode: .pixels, anchor: anchor)
            precondition(layout.frame(on: retina).origin == origin)
        }
        let oversized = WindowLayout(sizeMode: .pixels, pixelWidth: 10000, pixelHeight: 10000)
        precondition(oversized.frame(on: retina) == retina.visible)
        let initial = WindowLayout().frame(on: retina)
        precondition(retina.visible.contains(initial) && abs(initial.midX - retina.visible.midX) <= 0.5)
        precondition(abs(initial.midY - retina.visible.midY) <= 0.5)

        let example = CGRect(x: -1700, y: 75, width: 1450, height: 800)
        precondition(Display.containing(example, in: [retina, external])?.id == external.id)
        let captured = WindowPlacement(frame: example, display: external)
        precondition(captured.frame(on: external) == example)
        precondition(retina.visible.contains(captured.frame(on: retina)))

        let legacyData = Data("""
        [{"id":"example.browser","name":"Browser","placement":{"displayID":"external","x":220,"y":171,"width":1450,"height":800}},
         {"id":"example.editor","name":"Editor"}]
        """.utf8)
        let migrated = try JSONDecoder().decode([WindowRule].self, from: legacyData)
        precondition(migrated[0].layout == nil && migrated[0].placement?.frame(on: external) == example)
        precondition(migrated[1].layout == nil && migrated[1].placement == nil)
        print("Pixel sizing, nine anchors, monitor fallback and previous settings passed.")
    }
}
