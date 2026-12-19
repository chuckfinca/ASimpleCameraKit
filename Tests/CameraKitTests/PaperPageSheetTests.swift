import SwiftUI
import XCTest
@testable import ASimpleCameraKitUI

/// `PaperPageSheet` drawn to pixels: the paper in each appearance, and the staff lines where a page has its first
/// staves, or none when the style hides them.
@MainActor
final class PaperPageSheetTests: XCTestCase {
    private let size = CGSize(width: 150, height: 200)

    func testTheSheetIsThePaperColourInEachAppearance() throws {
        let light = try render(PaperPageSheet(), scheme: .light)
        XCTAssertEqual(light.pixel(x: 75, y: 190), RGB(252, 249, 242), "warm off-white")
        let dark = try render(PaperPageSheet(), scheme: .dark)
        XCTAssertEqual(dark.pixel(x: 75, y: 190), RGB(51, 51, 51), "a dim grey sheet")
    }

    func testTheFirstStaffLineCrossesTheSheetInsideItsMargins() throws {
        let sheet = try render(PaperPageSheet(), scheme: .light)
        let firstLine = Int(size.height * 0.18)
        XCTAssertLessThan(sheet.pixel(x: 75, y: firstLine).red, 252, "a line across the middle")
        XCTAssertEqual(sheet.pixel(x: 10, y: firstLine), RGB(252, 249, 242), "none in the margin")
    }

    func testAStyleWithoutStaffLinesIsBlank() throws {
        var style = PageThumbnailStyle.standard
        style.showsStaffLines = false
        let sheet = try render(PaperPageSheet(style: style), scheme: .light)
        XCTAssertEqual(sheet.pixel(x: 75, y: Int(size.height * 0.18)), RGB(252, 249, 242))
    }

    private func render(_ sheet: PaperPageSheet, scheme: ColorScheme) throws -> RenderedPixels {
        let renderer = ImageRenderer(content: sheet.frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme))
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage.flatMap(RenderedPixels.init))
    }
}

private struct RGB: Equatable, CustomStringConvertible {
    let red: Int, green: Int, blue: Int
    init(_ red: Int, _ green: Int, _ blue: Int) { (self.red, self.green, self.blue) = (red, green, blue) }

    /// Within one step of 255 each, as colour conversion rounds.
    static func == (a: RGB, b: RGB) -> Bool {
        abs(a.red - b.red) <= 1 && abs(a.green - b.green) <= 1 && abs(a.blue - b.blue) <= 1
    }

    var description: String { "(\(red), \(green), \(blue))" }
}

/// An image's pixels redrawn into sRGB bytes, so they can be read whatever the renderer's own format.
private struct RenderedPixels {
    let width: Int
    let bytes: [UInt8]

    init?(_ image: CGImage) {
        width = image.width
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        self.bytes = bytes
    }

    /// From the top left.
    func pixel(x: Int, y: Int) -> RGB {
        let start = (y * width + x) * 4
        return RGB(Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2]))
    }
}
