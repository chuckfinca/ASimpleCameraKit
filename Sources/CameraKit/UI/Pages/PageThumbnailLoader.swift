import ASimpleCameraKit
import Foundation
import ImageIO
import UIKit
import os

/// What reading a page image for a thumbnail came to.
public enum PageThumbnailLoad: Equatable, Sendable {
    case image(UIImage)
    case unreadable(PageThumbnailFailure)
}

/// Why a page image couldn't be shown.
public enum PageThumbnailFailure: Equatable, Sendable {
    case noFile
    case missingFile
    /// ImageIO couldn't open the file, or found no image in it.
    case undecodable
}

/// Reads page images for `PageThumbnail` off the main thread and keeps them in memory, so a list scrolled back
/// shows them at once instead of reading the files again.
public enum PageThumbnailLoader {
    /// The image already read for this file at this size, if the file hasn't changed since.
    public static func cachedImage(of url: URL, maxPixelSize: Int) -> UIImage? {
        cache.object(forKey: key(url, maxPixelSize))?.image
    }

    /// Reads the file unless the cache holds it unchanged. Call off the main thread.
    public static func load(_ url: URL?, maxPixelSize: Int) -> PageThumbnailLoad {
        guard let url else { return .unreadable(.noFile) }
        guard let modified = modificationDate(of: url) else { return unreadable(url, .missingFile) }
        let key = key(url, maxPixelSize)
        if let cached = cache.object(forKey: key), cached.modified == modified {
            return .image(cached.image)
        }
        guard let cgImage = PageImageProcessor.thumbnail(of: url, maxPixelSize: maxPixelSize) else {
            return unreadable(url, .undecodable)
        }
        let image = UIImage(cgImage: cgImage)
        cache.setObject(CachedThumbnail(image: image, modified: modified), forKey: key, cost: cgImage.bytesPerRow * cgImage.height)
        return .image(image)
    }

    /// Forgets every image read, for tests.
    public static func emptyCache() {
        cache.removeAllObjects()
    }

    // NSCache is thread-safe; `nonisolated(unsafe)` only tells Swift so.
    // 64 MB holds a few hundred row thumbnails (200 px, about 0.1 MB each) or five full pages (2048 px, about 12 MB).
    nonisolated(unsafe) private static let cache: NSCache<NSString, CachedThumbnail> = {
        let cache = NSCache<NSString, CachedThumbnail>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    private static func key(_ url: URL, _ maxPixelSize: Int) -> NSString {
        "\(url.standardizedFileURL.path)#\(maxPixelSize)" as NSString
    }

    /// The modification date tells a file replaced under the same name (a scan deleted and made again the same day)
    /// from the one cached.
    private static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private static func unreadable(_ url: URL, _ failure: PageThumbnailFailure) -> PageThumbnailLoad {
        #if DEBUG
        logger.debug("Page thumbnail of \(url.path, privacy: .public) can't be shown: \(String(describing: failure), privacy: .public)")
        #endif
        return .unreadable(failure)
    }

    private static let logger = Logger(subsystem: "ASimpleCameraKit", category: "PageThumbnail")
}

private final class CachedThumbnail {
    let image: UIImage
    let modified: Date

    init(image: UIImage, modified: Date) {
        self.image = image
        self.modified = modified
    }
}
