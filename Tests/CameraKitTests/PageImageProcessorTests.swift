import CoreImage
import ImageIO
import XCTest
@testable import ASimpleCameraKit

final class PageImageProcessorTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = TestImages.temporaryDirectory()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// A camera photo is stored sideways with a tag saying "turn me". The written page must be turned in its
    /// pixels and carry no tag, so readers that ignore the tag see it upright too.
    func testOrientationTagIsAppliedToThePixels() throws {
        // Stored 400 × 300 with red at the stored top left; tag 6 (.right) means "turn 90° clockwise to show".
        let data = TestImages.jpegData(TestImages.withRedTopLeft(width: 400, height: 300), orientation: .right)
        let url = directory.appendingPathComponent("upright.jpg")

        try PageImageProcessor.writeJPEG(PageImageProcessor.uprightImage(from: data), to: url)

        let written = TestImages.decode(url)
        XCTAssertEqual(written.width, 300)
        XCTAssertEqual(written.height, 400)
        let orientation = TestImages.properties(of: url)[kCGImagePropertyOrientation] as? Int
        XCTAssertTrue(orientation == nil || orientation == 1, "orientation tag \(String(describing: orientation))")
        // Turned clockwise, the stored top left is now the top right.
        let topRight = TestImages.colour(of: written, x: 290, yFromTop: 10)
        XCTAssertGreaterThan(topRight.red, 0.8)
        XCTAssertLessThan(topRight.green, 0.2)
        let topLeft = TestImages.colour(of: written, x: 10, yFromTop: 10)
        XCTAssertLessThan(topLeft.red, 0.7, "grey, not red")
        XCTAssertGreaterThan(topLeft.green, 0.4, "grey, not red")
    }

    func testWrittenPagesAreSRGBJPEG() throws {
        let url = directory.appendingPathComponent("page.jpg")
        try PageImageProcessor.writeJPEG(CIImage(cgImage: TestImages.plain(width: 64, height: 64)), to: url)

        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, "public.jpeg")
        XCTAssertEqual(TestImages.properties(of: url)[kCGImagePropertyProfileName] as? String, "sRGB IEC61966-2.1")
    }

    /// Nothing is scaled down: a 12 MP photo with no page found is written at 12 MP.
    func testAPhotoKeepsItsFullResolution() throws {
        let data = TestImages.jpegData(TestImages.plain(width: 4032, height: 3024), orientation: .right)

        let processed = try PageImageProcessor.process(.data(data), into: directory)

        XCTAssertEqual(processed.photoPixelSize, CGSize(width: 3024, height: 4032))
        let written = TestImages.decode(processed.photoFile)
        XCTAssertEqual(written.width, 3024)
        XCTAssertEqual(written.height, 4032)
        XCTAssertNil(processed.straightenedFile, "a plain grey photo has no page in it")
    }

    func testAPlainImageHasNoPage() throws {
        XCTAssertNil(try PageImageProcessor.detectPage(in: CIImage(cgImage: TestImages.plain(width: 400, height: 300))))
    }

    func testPerspectiveCorrectionSquaresUpASkewedPage() throws {
        let page = TestImages.skewedPage()
        let url = directory.appendingPathComponent("straightened.jpg")

        let straightened = PageImageProcessor.correctPerspective(of: CIImage(cgImage: page.image), corners: page.corners)
        try PageImageProcessor.writeJPEG(straightened, to: url)

        let written = TestImages.decode(url)
        let corners = page.corners
        let topEdge = hypot(corners.topRight.x - corners.topLeft.x, corners.topRight.y - corners.topLeft.y)
        let bottomEdge = hypot(corners.bottomRight.x - corners.bottomLeft.x, corners.bottomRight.y - corners.bottomLeft.y)
        let leftEdge = hypot(corners.topLeft.x - corners.bottomLeft.x, corners.topLeft.y - corners.bottomLeft.y)
        let rightEdge = hypot(corners.topRight.x - corners.bottomRight.x, corners.topRight.y - corners.bottomRight.y)
        // Not scaled down: at least as large as the page's longest edges in the photo. Core Image makes it taller
        // still (1664 here, against edges of about 1200), allowing for the far edge being foreshortened.
        XCTAssertGreaterThanOrEqual(CGFloat(written.width), max(topEdge, bottomEdge) * 0.98)
        XCTAssertGreaterThanOrEqual(CGFloat(written.height), max(leftEdge, rightEdge) * 0.98)

        // The table is cut away: just inside each corner is page, not table.
        let inset = 6
        for (x, y) in [(inset, inset), (written.width - inset, inset), (inset, written.height - inset),
                       (written.width - inset, written.height - inset)] {
            XCTAssertGreaterThan(TestImages.colour(of: written, x: x, yFromTop: y).red, 0.8, "corner at \(x), \(y)")
        }
        // The black square is where it was on the page.
        let marker = TestImages.colour(of: written,
                                       x: Int(page.markerAcross * CGFloat(written.width)),
                                       yFromTop: Int(page.markerDown * CGFloat(written.height)))
        XCTAssertLessThan(marker.red, 0.2)
    }

    /// Vision's document segmentation on a drawn page. Its corners must land near the drawn ones.
    /// Runs on Mac Catalyst (Apple silicon); skipped on the simulator, where the model's answers are wrong.
    func testFindsASyntheticPage() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Document segmentation gives wrong corners on the simulator; run on Mac Catalyst or a device.")
        #else
        let page = TestImages.skewedPage()

        let found = try XCTUnwrap(PageImageProcessor.detectPage(in: CIImage(cgImage: page.image)), "no page found")

        let tolerance = 0.03 * CGFloat(page.image.height)
        XCTAssertTrue(found.isClose(to: page.corners, tolerance: tolerance), "found \(found), drawn \(page.corners)")
        #endif
    }

    func testProcessWritesThePhotoAndTheStraightenedPage() throws {
        let page = TestImages.skewedPage()

        let processed = try PageImageProcessor.process(.image(page.image, .up), into: directory, findPage: { _ in page.corners })

        XCTAssertTrue(FileManager.default.fileExists(atPath: processed.photoFile.path))
        let straightenedFile = try XCTUnwrap(processed.straightenedFile)
        let straightened = TestImages.decode(straightenedFile)
        XCTAssertLessThan(straightened.width, page.image.width, "the table around the page is cut away")
    }
}
