import XCTest
@testable import ASimpleCameraKit

@MainActor
final class PageCaptureSessionTests: XCTestCase {
    private var directory: URL!
    private var session: PageCaptureSession!

    override func setUp() async throws {
        directory = TestImages.temporaryDirectory()
        // Finds the drawn page in `TestImages.skewedPage()` and nothing in other images, so these tests don't
        // depend on Vision (which can't find pages on the simulator).
        let skewed = TestImages.skewedPage()
        session = PageCaptureSession(workingDirectory: directory.appendingPathComponent("work")) { input, directory in
            try PageImageProcessor.process(input, into: directory) { image in
                image.extent.size == CGSize(width: skewed.image.width, height: skewed.image.height) ? skewed.corners : nil
            }
        }
    }

    override func tearDown() async throws {
        session.discardWorkingFiles()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Each test page is a grey image of its own width, so a page's width says which one it is.
    private func page(width: Int) -> PageInput {
        .data(TestImages.jpegData(TestImages.plain(width: width, height: 120)))
    }

    private func widths() -> [CGFloat?] {
        session.pages.map { $0.processed?.photoPixelSize.width }
    }

    func testPagesKeepTheOrderTheyWereAddedIn() async {
        // The first is by far the largest, so it would finish last if pages were processed side by side.
        session.addPage(.data(TestImages.jpegData(TestImages.plain(width: 3000, height: 4000))), source: .camera)
        session.addPage(page(width: 101), source: .photos)
        session.addPage(page(width: 102), source: .files)
        XCTAssertEqual(session.pages.map(\.state), [.processing, .processing, .processing])
        XCTAssertTrue(session.isProcessing)

        await session.waitUntilProcessed()

        XCTAssertFalse(session.isProcessing)
        XCTAssertEqual(widths(), [3000, 101, 102])
        XCTAssertEqual(session.pages.map(\.source), [.camera, .photos, .files])
    }

    func testRetakeKeepsThePagesPlace() async {
        session.addPage(page(width: 101), source: .camera)
        let middle = session.addPage(page(width: 102), source: .camera)
        session.addPage(page(width: 103), source: .camera)
        await session.waitUntilProcessed()
        let oldFile = try! XCTUnwrap(session.pages[1].processed?.photoFile)

        session.replacePage(middle, with: page(width: 150), source: .photos)
        await session.waitUntilProcessed()

        XCTAssertEqual(widths(), [101, 150, 103])
        XCTAssertEqual(session.pages[1].id, middle)
        XCTAssertEqual(session.pages[1].source, .photos)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFile.path), "the replaced photo's files are removed")
    }

    func testARetakeWhileProcessingWins() async {
        let id = session.addPage(page(width: 101), source: .camera)
        session.replacePage(id, with: page(width: 150), source: .camera)
        await session.waitUntilProcessed()

        XCTAssertEqual(widths(), [150])
    }

    func testRetakingAPageDeletedMeanwhileSaysSo() async {
        let id = session.addPage(page(width: 101), source: .camera)
        session.deletePage(id)

        XCTAssertFalse(session.replacePage(id, with: page(width: 150), source: .camera))
        XCTAssertEqual(session.pages, [])
    }

    func testDeleteAndReorder() async {
        let ids = (101...104).map { session.addPage(page(width: $0), source: .camera) }
        await session.waitUntilProcessed()

        session.deletePage(ids[1])
        session.movePages(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        XCTAssertEqual(widths(), [104, 101, 103])
    }

    func testAPageDeletedWhileProcessingStaysDeleted() async throws {
        let id = session.addPage(page(width: 101), source: .camera)
        session.deletePage(id)
        await session.waitUntilProcessed()

        XCTAssertEqual(session.pages, [])
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: session.workingDirectory.path)
        XCTAssertEqual(leftovers, [], "its files are removed when its processing ends")
    }

    func testTheBundleHasThePagesInTheSessionsOrder() async throws {
        session.addPage(page(width: 101), source: .camera)
        session.addPage(.data(Data("not an image".utf8)), source: .files)
        session.addPage(page(width: 103), source: .photos)
        session.addPage(.image(TestImages.skewedPage().image, .up), source: .camera)
        await session.waitUntilProcessed()
        session.movePages(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        session.title = "  Gavotte "

        let bundle = try await session.writeBundle(to: directory.appendingPathComponent("Gavotte.pagebundle"))

        guard case .failed = session.pages[2].state else { return XCTFail("the unreadable page should fail") }
        XCTAssertEqual(bundle.manifest.title, "Gavotte")
        XCTAssertEqual(bundle.manifest.pages.map(\.source), [.photos, .camera, .camera], "the failed page is left out")
        XCTAssertEqual(bundle.manifest.pages.map(\.perspectiveCorrected), [false, false, true])
        XCTAssertEqual(bundle.pageURLs.prefix(2).map { TestImages.decode($0).width }, [103, 101])
    }

    func testUsingTheWholePhotoInsteadOfTheStraightenedPage() async throws {
        let id = session.addPage(.image(TestImages.skewedPage().image, .up), source: .camera)
        await session.waitUntilProcessed()
        session.setUsesStraightened(false, for: id)
        session.title = ""

        let bundle = try await session.writeBundle(to: directory.appendingPathComponent("Whole.pagebundle"))

        XCTAssertNil(bundle.manifest.title)
        XCTAssertEqual(bundle.manifest.pages.map(\.perspectiveCorrected), [false])
        XCTAssertEqual(TestImages.decode(bundle.pageURLs[0]).width, 1200)
    }

    func testWritingNoPagesFails() async {
        do {
            try await session.writeBundle(to: directory.appendingPathComponent("Empty.pagebundle"))
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? PageCaptureError, .noPages)
        }
    }

    func testDiscardRemovesTheWorkingFiles() async {
        session.addPage(page(width: 101), source: .camera)
        await session.waitUntilProcessed()
        XCTAssertTrue(FileManager.default.fileExists(atPath: session.workingDirectory.path))

        session.discardWorkingFiles()

        XCTAssertFalse(FileManager.default.fileExists(atPath: session.workingDirectory.path))
        XCTAssertEqual(session.pages, [])
    }
}
