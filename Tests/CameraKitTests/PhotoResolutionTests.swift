import CoreMedia
import XCTest
@testable import ASimpleCameraKit

/// Choosing the photo size from what a camera format supports, without a camera.
final class PhotoResolutionTests: XCTestCase {
    private func size(_ width: Int32, _ height: Int32) -> CMVideoDimensions {
        CMVideoDimensions(width: width, height: height)
    }

    /// As listed by a 48 MP iPhone's photo format: 12, 24 and 48 MP, not in size order.
    private var fortyEightMegapixelCamera: [CMVideoDimensions] {
        [size(8064, 6048), size(4032, 3024), size(5712, 4284)]
    }

    private func pair(_ dimensions: CMVideoDimensions?) -> [Int32]? {
        dimensions.map { [$0.width, $0.height] }
    }

    func testTwelveMegapixelsPicksTheTwelveMegapixelSize() {
        XCTAssertEqual(pair(PhotoResolution.twelveMegapixels.dimensions(from: fortyEightMegapixelCamera)), [4032, 3024])
    }

    func testMaximumPicksTheLargest() {
        XCTAssertEqual(pair(PhotoResolution.maximum.dimensions(from: fortyEightMegapixelCamera)), [8064, 6048])
    }

    func testLongEdgePicksTheSmallestThatReachesIt() {
        XCTAssertEqual(pair(PhotoResolution.longEdge(5000).dimensions(from: fortyEightMegapixelCamera)), [5712, 4284])
        XCTAssertEqual(pair(PhotoResolution.longEdge(5712).dimensions(from: fortyEightMegapixelCamera)), [5712, 4284])
    }

    func testLongEdgeNeverAsksForLessThan3000() {
        let camera = [size(1920, 1080), size(3264, 2448), size(4032, 3024)]
        XCTAssertEqual(pair(PhotoResolution.longEdge(1000).dimensions(from: camera)), [3264, 2448])
    }

    func testWhenNothingIsLargeEnoughTheLargestIsUsed() {
        let camera = [size(1920, 1080), size(3264, 2448)]
        XCTAssertEqual(pair(PhotoResolution.twelveMegapixels.dimensions(from: camera)), [3264, 2448])
        XCTAssertEqual(pair(PhotoResolution.longEdge(9000).dimensions(from: fortyEightMegapixelCamera)), [8064, 6048])
    }

    func testStandardAndAnEmptyListAskForNothing() {
        XCTAssertNil(PhotoResolution.standard.dimensions(from: fortyEightMegapixelCamera))
        XCTAssertNil(PhotoResolution.maximum.dimensions(from: []))
    }

    func testPageCaptureDefaultsToTwelveMegapixels() {
        XCTAssertEqual(PageCaptureOptions.standard.photoResolution, .twelveMegapixels)
    }
}
