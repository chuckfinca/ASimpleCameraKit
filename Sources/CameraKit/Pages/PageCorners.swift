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

    /// The corners of a whole image of this size: straightening with them changes nothing.
    public static func whole(_ size: CGSize) -> PageCorners {
        PageCorners(topLeft: CGPoint(x: 0, y: size.height), topRight: CGPoint(x: size.width, y: size.height),
                    bottomRight: CGPoint(x: size.width, y: 0), bottomLeft: .zero)
    }

    /// Whether these corners can be straightened: a convex quadrilateral, not crossed over or mirrored (top left
    /// really above and left of the rest), and not squashed thinner than `minimumSide` pixels.
    public func isUsable(minimumSide: CGFloat = 8) -> Bool {
        let points = [topLeft, topRight, bottomRight, bottomLeft]
        for index in points.indices {
            let previous = points[(index + 3) % 4], current = points[index], next = points[(index + 1) % 4]
            let incoming = CGVector(dx: current.x - previous.x, dy: current.y - previous.y)
            let outgoing = CGVector(dx: next.x - current.x, dy: next.y - current.y)
            // Going top left → top right → bottom right → bottom left with y up turns clockwise at every corner.
            let turn = incoming.dx * outgoing.dy - incoming.dy * outgoing.dx
            guard turn < 0, hypot(outgoing.dx, outgoing.dy) >= minimumSide else { return false }
        }
        return area >= minimumSide * minimumSide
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
