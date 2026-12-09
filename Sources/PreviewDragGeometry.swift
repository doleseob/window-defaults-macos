import CoreGraphics

enum PreviewHandle: CaseIterable {
    case move, topLeft, topRight, bottomLeft, bottomRight

    var resizes: Bool { self != .move }

    func frame(from start: CGRect, translation: CGSize, within bounds: CGRect, minimum: CGSize) -> CGRect {
        if self == .move {
            let x = min(max(start.minX + translation.width, bounds.minX), bounds.maxX - start.width)
            let y = min(max(start.minY + translation.height, bounds.minY), bounds.maxY - start.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: start.size)
        }

        let movesLeft = self == .topLeft || self == .bottomLeft
        let movesBottom = self == .bottomLeft || self == .bottomRight
        let minimumWidth = min(start.width, max(1, minimum.width))
        let minimumHeight = min(start.height, max(1, minimum.height))
        let left = movesLeft
            ? min(max(start.minX + translation.width, bounds.minX), start.maxX - minimumWidth)
            : start.minX
        let right = movesLeft
            ? start.maxX
            : max(min(start.maxX + translation.width, bounds.maxX), start.minX + minimumWidth)
        let bottom = movesBottom
            ? min(max(start.minY + translation.height, bounds.minY), start.maxY - minimumHeight)
            : start.minY
        let top = movesBottom
            ? start.maxY
            : max(min(start.maxY + translation.height, bounds.maxY), start.minY + minimumHeight)
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }
}
