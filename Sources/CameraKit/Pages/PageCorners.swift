import CoreGraphics

/// The four corners of a page in an image, in pixels, in Core Image's coordinates: origin at the bottom left, y up.
/// "Top" is the top of the page as it reads.
public struct PageCorners: Sendable, Equatable {
    public var topLeft: CGPoint
    public var topRight: CGPoint
    public var bottomRight: CGPoint
    public var bottomLeft: CGPoint

    public init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    /// Area of the quadrilateral (shoelace formula), in square pixels.
    public var area: CGFloat {
        let points = [topLeft, topRight, bottomRight, bottomLeft]
        var twiceArea: CGFloat = 0
        for index in points.indices {
            let current = points[index]
            let next = points[(index + 1) % points.count]
            twiceArea += current.x * next.y - next.x * current.y
        }
        return abs(twiceArea) / 2
    }

    /// Each corner moved by at most `tolerance` pixels from the other's.
    public func isClose(to other: PageCorners, tolerance: CGFloat) -> Bool {
        zip([topLeft, topRight, bottomRight, bottomLeft], [other.topLeft, other.topRight, other.bottomRight, other.bottomLeft])
            .allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) <= tolerance }
    }
}
