import CoreGraphics

/// An image of `pixelSize` drawn scaled to fit, centred, in a view of `viewSize`; converts between the view's
/// points (origin top left, y down) and the image's pixels in Core Image's coordinates (origin bottom left, y up),
/// which is what `PageCorners` uses.
public struct FittedImage: Equatable, Sendable {
    public let pixelSize: CGSize
    public let viewSize: CGSize

    public init(pixelSize: CGSize, viewSize: CGSize) {
        self.pixelSize = pixelSize
        self.viewSize = viewSize
    }

    /// View points per image pixel.
    public var scale: CGFloat {
        guard pixelSize.width > 0, pixelSize.height > 0 else { return 0 }
        return min(viewSize.width / pixelSize.width, viewSize.height / pixelSize.height)
    }

    /// Where the image is drawn, in view points.
    public var frame: CGRect {
        let size = CGSize(width: pixelSize.width * scale, height: pixelSize.height * scale)
        return CGRect(x: (viewSize.width - size.width) / 2, y: (viewSize.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    public func viewPoint(forPixel pixel: CGPoint) -> CGPoint {
        CGPoint(x: frame.minX + pixel.x * scale, y: frame.minY + (pixelSize.height - pixel.y) * scale)
    }

    /// The pixel under a view point, kept inside the image.
    public func pixel(forViewPoint point: CGPoint) -> CGPoint {
        guard scale > 0 else { return .zero }
        let x = (point.x - frame.minX) / scale
        let y = pixelSize.height - (point.y - frame.minY) / scale
        return CGPoint(x: min(max(x, 0), pixelSize.width), y: min(max(y, 0), pixelSize.height))
    }
}
