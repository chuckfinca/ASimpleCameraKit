import XCTest
@testable import ASimpleCameraKit

final class PageBundleTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = TestImages.temporaryDirectory()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The manifest's JSON as the other readers of the format see it (PAGE_BUNDLE.md).
    func testManifestJSONMatchesTheFormat() throws {
        let manifest = PageBundleManifest(created: Date(timeIntervalSince1970: 1_781_600_000), title: nil, pages: [
            .init(file: "page-001.jpg", source: .camera, perspectiveCorrected: true),
            .init(file: "page-002.jpg", source: .photos, perspectiveCorrected: false),
        ])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: manifest.jsonData()) as? [String: Any])

        XCTAssertEqual(Set(json.keys), ["version", "created", "title", "pages"])
        XCTAssertEqual(json["version"] as? Int, 1)
        XCTAssertEqual(json["created"] as? String, "2026-06-16T08:53:20Z")
        XCTAssertTrue(json["title"] is NSNull, "a missing title is written as null, not left out")
        let pages = try XCTUnwrap(json["pages"] as? [[String: Any]])
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages[0]["file"] as? String, "page-001.jpg")
        XCTAssertEqual(pages[0]["source"] as? String, "camera")
        XCTAssertEqual(pages[0]["perspectiveCorrected"] as? Bool, true)
        XCTAssertEqual(pages[1]["source"] as? String, "photos")
        XCTAssertEqual(pages[1]["perspectiveCorrected"] as? Bool, false)
        XCTAssertEqual(Set(pages[0].keys), ["file", "source", "perspectiveCorrected"])
    }

    func testManifestReadsDatesWithFractionalSeconds() throws {
        let json = #"{"version": 1, "created": "2026-12-16T09:30:00.250Z", "title": "Minuet", "pages": []}"#
        let manifest = try PageBundleManifest.decode(from: Data(json.utf8))
        XCTAssertEqual(manifest.title, "Minuet")
        XCTAssertEqual(manifest.created.timeIntervalSince1970, 1_797_413_400.25, accuracy: 0.001)
    }

    func testBundleRoundTrip() throws {
        let sources: [PageSource] = [.camera, .files, .photos]
        let pages = try sources.enumerated().map { index, source in
            let file = directory.appendingPathComponent("input-\(index).jpg")
            try TestImages.jpegData(TestImages.plain(width: 100 + index, height: 200)).write(to: file)
            return PageBundle.PageToWrite(jpegFile: file, source: source, perspectiveCorrected: index != 1)
        }
        let created = Date(timeIntervalSince1970: 1_797_413_400)
        let url = directory.appendingPathComponent("Minuet.pagebundle")

        let written = try PageBundle.write(pages: pages, title: "Minuet in G", created: created, to: url)
        let read = try PageBundle(contentsOf: url)

        XCTAssertEqual(read, written)
        XCTAssertEqual(read.manifest.version, 1)
        XCTAssertEqual(read.manifest.title, "Minuet in G")
        XCTAssertEqual(read.manifest.created, created)
        XCTAssertEqual(read.manifest.pages.map(\.file), ["page-001.jpg", "page-002.jpg", "page-003.jpg"])
        XCTAssertEqual(read.manifest.pages.map(\.source), sources)
        XCTAssertEqual(read.manifest.pages.map(\.perspectiveCorrected), [true, false, true])
        for (pageURL, page) in zip(read.pageURLs, pages) {
            XCTAssertEqual(try Data(contentsOf: pageURL), try Data(contentsOf: page.jpegFile))
        }
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix(".") }
        XCTAssertEqual(leftovers, [], "no staging directory is left behind")
    }

    func testWriteRefusesAnExistingBundle() throws {
        let file = directory.appendingPathComponent("input.jpg")
        try TestImages.jpegData(TestImages.plain(width: 10, height: 10)).write(to: file)
        let url = directory.appendingPathComponent("Taken.pagebundle")
        try PageBundle.write(pages: [.init(jpegFile: file, source: .files, perspectiveCorrected: false)], title: nil, to: url)
        XCTAssertThrowsError(try PageBundle.write(pages: [], title: nil, to: url)) { error in
            XCTAssertEqual(error as? PageBundleError, .alreadyExists(url))
        }
    }

    func testReaderRejectsAnUnknownVersion() throws {
        let url = try bundle(manifest: #"{"version": 2, "created": "2026-12-16T09:30:00Z", "title": null, "pages": []}"#)
        XCTAssertThrowsError(try PageBundle(contentsOf: url)) { error in
            XCTAssertEqual(error as? PageBundleError, .unsupportedVersion(2))
        }
    }

    func testReaderRejectsAMissingPage() throws {
        let url = try bundle(manifest: #"{"version": 1, "created": "2026-12-16T09:30:00Z", "title": null, "pages": [{"file": "page-001.jpg", "source": "camera", "perspectiveCorrected": true}]}"#)
        XCTAssertThrowsError(try PageBundle(contentsOf: url)) { error in
            XCTAssertEqual(error as? PageBundleError, .missingPage("page-001.jpg"))
        }
    }

    func testReaderRejectsAPageOutsideTheBundle() throws {
        let url = try bundle(manifest: #"{"version": 1, "created": "2026-12-16T09:30:00Z", "title": null, "pages": [{"file": "../secret.jpg", "source": "files", "perspectiveCorrected": false}]}"#)
        XCTAssertThrowsError(try PageBundle(contentsOf: url)) { error in
            XCTAssertEqual(error as? PageBundleError, .invalidPageFileName("../secret.jpg"))
        }
    }

    /// A manifest holds file names, never paths, so an absolute one is refused like any path: no bundle written by
    /// the kit ever held one (checked against two bundles from a phone, 2026-12-19).
    func testReaderRejectsAnAbsolutePagePath() throws {
        let path = "/var/mobile/Containers/Data/Application/0000/Documents/Scans/Old.pagebundle/page-001.jpg"
        let url = try bundle(manifest: #"{"version": 1, "created": "2026-12-16T09:30:00Z", "title": null, "pages": [{"file": "\#(path)", "source": "camera", "perspectiveCorrected": true}]}"#)
        XCTAssertThrowsError(try PageBundle(contentsOf: url)) { error in
            XCTAssertEqual(error as? PageBundleError, .invalidPageFileName(path))
        }
    }

    /// Reinstalling an app moves its container to a new path; the pages are found from wherever the bundle now is.
    func testABundleMovedToAnotherFolderFindsItsPagesThere() throws {
        let file = directory.appendingPathComponent("input.jpg")
        try TestImages.jpegData(TestImages.plain(width: 10, height: 10)).write(to: file)
        let before = directory.appendingPathComponent("Old container/Scans/Scan.pagebundle")
        try PageBundle.write(pages: [.init(jpegFile: file, source: .camera, perspectiveCorrected: false)], title: nil, to: before)
        let after = directory.appendingPathComponent("New container/Scans/Scan.pagebundle")
        try FileManager.default.createDirectory(at: after.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: before, to: after)

        let moved = try PageBundle(contentsOf: after)
        XCTAssertEqual(moved.pageURLs, [after.appendingPathComponent("page-001.jpg")])
        XCTAssertTrue(FileManager.default.fileExists(atPath: moved.pageURLs[0].path))
    }

    func testAvailableURLNumbersTakenNamesAndCleansThem() throws {
        let first = PageBundle.availableURL(named: "Bach: Minuet/1", in: directory)
        XCTAssertEqual(first.lastPathComponent, "Bach- Minuet-1.pagebundle")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: false)
        XCTAssertEqual(PageBundle.availableURL(named: "Bach: Minuet/1", in: directory).lastPathComponent,
                       "Bach- Minuet-1 2.pagebundle")
        XCTAssertEqual(PageBundle.availableURL(named: "  ", in: directory).lastPathComponent, "Pages.pagebundle")
    }

    func testBundlesInADirectoryAreListedNewestFirst() throws {
        let file = directory.appendingPathComponent("input.jpg")
        try TestImages.jpegData(TestImages.plain(width: 10, height: 10)).write(to: file)
        let page = PageBundle.PageToWrite(jpegFile: file, source: .camera, perspectiveCorrected: false)
        try PageBundle.write(pages: [page], title: "Older", created: Date(timeIntervalSince1970: 1_000), to: directory.appendingPathComponent("a.pagebundle"))
        try PageBundle.write(pages: [page], title: "Newer", created: Date(timeIntervalSince1970: 2_000), to: directory.appendingPathComponent("b.pagebundle"))
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("broken.pagebundle"), withIntermediateDirectories: false)

        XCTAssertEqual(PageBundle.bundles(in: directory).map(\.manifest.title), ["Newer", "Older"])
    }

    private func bundle(manifest: String) throws -> URL {
        let url = directory.appendingPathComponent("Test.pagebundle")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data(manifest.utf8).write(to: url.appendingPathComponent("manifest.json"))
        return url
    }
}
