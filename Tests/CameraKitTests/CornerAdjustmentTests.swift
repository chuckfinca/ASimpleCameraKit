import CoreImage
import XCTest
@testable import ASimpleCameraKit

/// Placing a page's corners by hand: which corners are usable, the view geometry, and straightening again.
@MainActor
final class CornerAdjustmentTests: XCTestCase {
    func testTheWholeImageIsUsable() {
        XCTAssertTrue(PageCorners.whole(CGSize(width: 300, height: 400)).isUsable())
        XCTAssertTrue(TestImages.skewedPage().corners.isUsable())
    }

    func testCrossedMirroredConcaveAndSquashedCornersAreNot() {
        let whole = PageCorners.whole(CGSize(width: 300, height: 400))
        var crossed = whole
        swap(&crossed.topRight, &crossed.bottomRight) // a bow tie
        XCTAssertFalse(crossed.isUsable())
        var mirrored = whole
        swap(&mirrored.topLeft, &mirrored.topRight)
        swap(&mirrored.bottomLeft, &mirrored.bottomRight)
        XCTAssertFalse(mirrored.isUsable(), "left and right swapped would straighten into a mirror image")
        var concave = whole
        concave.topLeft = CGPoint(x: 200, y: 150) // pushed in past the diagonal
        XCTAssertFalse(concave.isUsable())
        var squashed = whole
        squashed.topLeft = CGPoint(x: 0, y: 2)
        squashed.topRight = CGPoint(x: 300, y: 2)
        XCTAssertFalse(squashed.isUsable())
    }

    func testFittedImageMapsPixelsToPointsAndBack() {
        // 1000 × 2000 pixels in a 400 × 400 view: scale 0.2, drawn 200 × 400, centred at x 100.
        let fitted = FittedImage(pixelSize: CGSize(width: 1000, height: 2000), viewSize: CGSize(width: 400, height: 400))
        XCTAssertEqual(fitted.scale, 0.2, accuracy: 1e-9)
        XCTAssertEqual(fitted.frame, CGRect(x: 100, y: 0, width: 200, height: 400))
        XCTAssertEqual(fitted.viewPoint(forPixel: CGPoint(x: 0, y: 2000)), CGPoint(x: 100, y: 0), "top left")
        XCTAssertEqual(fitted.viewPoint(forPixel: CGPoint(x: 1000, y: 0)), CGPoint(x: 300, y: 400), "bottom right")
        let pixel = fitted.pixel(forViewPoint: CGPoint(x: 150, y: 100))
        XCTAssertEqual(pixel.x, 250, accuracy: 1e-9)
        XCTAssertEqual(pixel.y, 1500, accuracy: 1e-9)
        XCTAssertEqual(fitted.pixel(forViewPoint: CGPoint(x: -50, y: 900)), CGPoint(x: 0, y: 0), "kept inside")
    }

    func testPlacedCornersStraightenThePageAndGoIntoTheBundle() async throws {
        let directory = TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // A page finder that finds nothing, as on the simulator.
        let session = PageCaptureSession(workingDirectory: directory.appendingPathComponent("work")) { input, directory in
            try PageImageProcessor.process(input, into: directory, findPage: { _ in nil })
        }
        let page = TestImages.skewedPage()
        let id = session.addPage(.image(page.image, .up), source: .photos)
        await session.waitUntilProcessed()
        XCTAssertNil(session.pages[0].processed?.straightenedFile)

        session.setCorners(page.corners, for: id)
        await session.waitUntilProcessed()

        let processed = try XCTUnwrap(session.pages[0].processed)
        XCTAssertEqual(processed.corners, page.corners)
        let straightened = TestImages.decode(try XCTUnwrap(processed.straightenedFile))
        let marker = TestImages.colour(of: straightened, x: Int(page.markerAcross * CGFloat(straightened.width)),
                                       yFromTop: Int(page.markerDown * CGFloat(straightened.height)))
        XCTAssertLessThan(marker.red, 0.2, "the black square is where it was on the page")
        XCTAssertGreaterThan(TestImages.colour(of: straightened, x: 6, yFromTop: 6).red, 0.8, "the table is cut away")
        let bundle = try await session.writeBundle(to: directory.appendingPathComponent("Placed.pagebundle"))
        XCTAssertEqual(bundle.manifest.pages.map(\.perspectiveCorrected), [true])
        session.discardWorkingFiles()
    }

    func testPlacingCornersAgainReplacesTheStraightenedFile() async throws {
        let directory = TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = PageCaptureSession(workingDirectory: directory.appendingPathComponent("work"))
        let page = TestImages.skewedPage()
        let id = session.addPage(.image(page.image, .up), source: .photos)
        await session.waitUntilProcessed()
        session.setCorners(page.corners, for: id)
        await session.waitUntilProcessed()
        let first = try XCTUnwrap(session.pages[0].processed?.straightenedFile)

        session.setCorners(PageCorners.whole(CGSize(width: 1200, height: 1600)), for: id)
        await session.waitUntilProcessed()

        let second = try XCTUnwrap(session.pages[0].processed?.straightenedFile)
        XCTAssertNotEqual(first, second)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path), "the old straightened page is removed")
        XCTAssertEqual(TestImages.decode(second).width, 1200, "whole-image corners give the photo back")
        session.discardWorkingFiles()
    }

    func testUnusableCornersAndARetakeInBetweenChangeNothing() async throws {
        let directory = TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = PageCaptureSession(workingDirectory: directory.appendingPathComponent("work"))
        let page = TestImages.skewedPage()
        let id = session.addPage(.image(page.image, .up), source: .photos)
        await session.waitUntilProcessed()
        let before = session.pages[0].processed

        var crossed = page.corners
        swap(&crossed.topRight, &crossed.bottomRight)
        session.setCorners(crossed, for: id)
        await session.waitUntilProcessed()
        XCTAssertEqual(session.pages[0].processed, before)

        session.setCorners(page.corners, for: id)
        session.replacePage(id, with: .data(TestImages.jpegData(TestImages.plain(width: 150, height: 100))), source: .camera)
        await session.waitUntilProcessed()
        XCTAssertEqual(session.pages[0].processed?.photoPixelSize.width, 150, "the retake wins")
        XCTAssertNil(session.pages[0].processed?.corners)
        session.discardWorkingFiles()
    }
}
