import XCTest
@testable import ASimpleCameraKitUI

final class PageThumbnailLoaderTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = TestImages.temporaryDirectory()
        PageThumbnailLoader.emptyCache()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        PageThumbnailLoader.emptyCache()
    }

    /// The thumbnail used to keep its spinner forever when the image couldn't be read; now it ends unreadable.
    func testAMissingFileEndsUnreadableNotLoading() {
        let load = PageThumbnailLoader.load(directory.appendingPathComponent("page-001.jpg"), maxPixelSize: 200)
        XCTAssertEqual(load, .unreadable(.missingFile))
        XCTAssertEqual(PageThumbnail.Phase(load), .unreadable(.missingFile))
        XCTAssertNotEqual(PageThumbnail.Phase(load), .loading)
    }

    func testNoURLEndsUnreadable() {
        XCTAssertEqual(PageThumbnailLoader.load(nil, maxPixelSize: 200), .unreadable(.noFile))
    }

    func testAFileThatIsNoImageEndsUnreadable() throws {
        let url = directory.appendingPathComponent("page-001.jpg")
        try Data("not a picture".utf8).write(to: url)
        XCTAssertEqual(PageThumbnailLoader.load(url, maxPixelSize: 200), .unreadable(.undecodable))
    }

    func testAPageIsReadSmallAndKeptForNextTime() throws {
        let url = try writePage(width: 1200, height: 1600)
        XCTAssertNil(PageThumbnailLoader.cachedImage(of: url, maxPixelSize: 200))

        guard case .image(let first) = PageThumbnailLoader.load(url, maxPixelSize: 200) else { return XCTFail("not read") }
        XCTAssertEqual(first.size, CGSize(width: 150, height: 200))
        XCTAssertTrue(PageThumbnailLoader.cachedImage(of: url, maxPixelSize: 200) === first)
        guard case .image(let second) = PageThumbnailLoader.load(url, maxPixelSize: 200) else { return XCTFail("not read") }
        XCTAssertTrue(second === first, "read from memory, not decoded again")
        XCTAssertNil(PageThumbnailLoader.cachedImage(of: url, maxPixelSize: 480), "each size is kept on its own")
    }

    /// A scan deleted and made again the same day has the same bundle name, so the same page path.
    func testAFileReplacedUnderTheSameNameIsReadAgain() throws {
        let url = try writePage(width: 1200, height: 1600)
        guard case .image(let first) = PageThumbnailLoader.load(url, maxPixelSize: 200) else { return XCTFail("not read") }
        try FileManager.default.removeItem(at: url)
        _ = try writePage(width: 1600, height: 1200)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)

        guard case .image(let second) = PageThumbnailLoader.load(url, maxPixelSize: 200) else { return XCTFail("not read") }
        XCTAssertFalse(second === first)
        XCTAssertEqual(second.size, CGSize(width: 200, height: 150))
    }

    func testAFileDeletedAfterItWasReadEndsUnreadable() throws {
        let url = try writePage(width: 300, height: 400)
        XCTAssertNotEqual(PageThumbnailLoader.load(url, maxPixelSize: 200), .unreadable(.missingFile))
        try FileManager.default.removeItem(at: url)
        XCTAssertEqual(PageThumbnailLoader.load(url, maxPixelSize: 200), .unreadable(.missingFile))
    }

    private func writePage(width: Int, height: Int) throws -> URL {
        let url = directory.appendingPathComponent("page-001.jpg")
        try TestImages.jpegData(TestImages.plain(width: width, height: height)).write(to: url)
        return url
    }
}
