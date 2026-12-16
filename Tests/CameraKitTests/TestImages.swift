import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import ASimpleCameraKit

/// Images drawn for tests. CGContext's origin is at the bottom left, as Core Image's is, so points here are in
/// the same coordinates as `PageCorners`.
enum TestImages {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func context(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    /// A plain grey image with a red square in the corner nearest `markerCorner`'s point.
    static func plain(width: Int, height: Int, grey: CGFloat = 0.5) -> CGImage {
        let context = context(width: width, height: height)
        context.setFillColor(CGColor(gray: grey, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    /// Grey with a red square at the top left (as stored, before any orientation tag).
    static func withRedTopLeft(width: Int, height: Int) -> CGImage {
        let context = context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        let side = min(width, height) / 4
        context.fill(CGRect(x: 0, y: height - side, width: side, height: side))
        return context.makeImage()!
    }

    /// A white page, seen at an angle, on a dark table, with a black square near the page's top-left corner.
    struct SkewedPage {
        let image: CGImage
        let corners: PageCorners
        /// Where the black square's centre is on the page, 0…1 from the page's left and from its top.
        let markerAcross: CGFloat
        let markerDown: CGFloat
    }

    static func skewedPage(width: Int = 1200, height: Int = 1600) -> SkewedPage {
        let w = CGFloat(width), h = CGFloat(height)
        let corners = PageCorners(topLeft: CGPoint(x: 0.22 * w, y: 0.88 * h),
                                  topRight: CGPoint(x: 0.80 * w, y: 0.85 * h),
                                  bottomRight: CGPoint(x: 0.90 * w, y: 0.10 * h),
                                  bottomLeft: CGPoint(x: 0.10 * w, y: 0.14 * h))
        let context = context(width: width, height: height)
        context.setFillColor(CGColor(gray: 0.12, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(gray: 0.97, alpha: 1))
        fill(context, [corners.topLeft, corners.topRight, corners.bottomRight, corners.bottomLeft])

        // A small square around (across, down) on the page. Bilinear placement is close enough to the true
        // perspective mapping for a square this small.
        let across: CGFloat = 0.25, down: CGFloat = 0.2, half: CGFloat = 0.05
        func onPage(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            let top = lerp(corners.topLeft, corners.topRight, u)
            let bottom = lerp(corners.bottomLeft, corners.bottomRight, u)
            return lerp(top, bottom, v)
        }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        fill(context, [onPage(across - half, down - half), onPage(across + half, down - half),
                       onPage(across + half, down + half), onPage(across - half, down + half)])
        return SkewedPage(image: context.makeImage()!, corners: corners, markerAcross: across, markerDown: down)
    }

    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    private static func fill(_ context: CGContext, _ points: [CGPoint]) {
        context.beginPath()
        context.addLines(between: points)
        context.closePath()
        context.fillPath()
    }

    /// JPEG file data for `image`, with an orientation tag if given.
    static func jpegData(_ image: CGImage, orientation: CGImagePropertyOrientation? = nil) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.95]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation.rawValue }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    static func decode(_ url: URL) -> CGImage {
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
        return CGImageSourceCreateImageAtIndex(source, 0, nil)!
    }

    static func properties(of url: URL) -> [CFString: Any] {
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
    }

    /// The colour at a point given from the top left, as 0…1 RGB.
    static func colour(of image: CGImage, x: Int, yFromTop: Int) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let context = context(width: 1, height: 1)
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - yFromTop), width: image.width, height: image.height))
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        return (CGFloat(pixels[0]) / 255, CGFloat(pixels[1]) / 255, CGFloat(pixels[2]) / 255)
    }

    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KitTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
