import Foundation

/// A directory `<name>.pagebundle/` holding `manifest.json` and one JPEG per page (PAGE_BUNDLE.md).
public struct PageBundle: Sendable, Equatable {
    public static let pathExtension = "pagebundle"
    public static let manifestFileName = "manifest.json"

    public let url: URL
    public let manifest: PageBundleManifest

    /// The page images, in reading order.
    public var pageURLs: [URL] {
        manifest.pages.map { url.appendingPathComponent($0.file, isDirectory: false) }
    }

    /// Reads and checks a bundle: a known version, and every listed page present as a plain file in the bundle.
    public init(contentsOf url: URL) throws {
        let manifestURL = url.appendingPathComponent(Self.manifestFileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw PageBundleError.missingManifest(url)
        }
        let manifest = try PageBundleManifest.decode(from: Data(contentsOf: manifestURL))
        guard manifest.version == PageBundleManifest.currentVersion else {
            throw PageBundleError.unsupportedVersion(manifest.version)
        }
        for page in manifest.pages {
            guard Self.isPlainFileName(page.file) else { throw PageBundleError.invalidPageFileName(page.file) }
            let pageURL = url.appendingPathComponent(page.file, isDirectory: false)
            guard FileManager.default.fileExists(atPath: pageURL.path) else {
                throw PageBundleError.missingPage(page.file)
            }
        }
        self.url = url
        self.manifest = manifest
    }

    /// One page to write: an already encoded JPEG file (quality 0.9, sRGB, upright pixels), copied into the bundle.
    public struct PageToWrite: Sendable {
        public var jpegFile: URL
        public var source: PageSource
        public var perspectiveCorrected: Bool

        public init(jpegFile: URL, source: PageSource, perspectiveCorrected: Bool) {
            self.jpegFile = jpegFile
            self.source = source
            self.perspectiveCorrected = perspectiveCorrected
        }
    }

    /// Writes a bundle at `url`, which must not exist yet. Pages are named `page-001.jpg`, `page-002.jpg`, …
    /// in the order given. The bundle is assembled beside `url` and moved into place, so a reader never sees half of one.
    @discardableResult
    public static func write(pages: [PageToWrite], title: String?, created: Date = Date(), to url: URL) throws -> PageBundle {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: url.path) else { throw PageBundleError.alreadyExists(url) }
        let parent = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".\(UUID().uuidString).partial", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            var entries: [PageBundleManifest.Page] = []
            for (index, page) in pages.enumerated() {
                let fileName = pageFileName(number: index + 1)
                try fileManager.copyItem(at: page.jpegFile, to: staging.appendingPathComponent(fileName, isDirectory: false))
                entries.append(.init(file: fileName, source: page.source, perspectiveCorrected: page.perspectiveCorrected))
            }
            let manifest = PageBundleManifest(created: created, title: title, pages: entries)
            try manifest.jsonData().write(to: staging.appendingPathComponent(manifestFileName, isDirectory: false))
            try fileManager.moveItem(at: staging, to: url)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
        return try PageBundle(contentsOf: url)
    }

    /// `page-001.jpg` for 1; numbers past 999 simply get longer.
    public static func pageFileName(number: Int) -> String {
        String(format: "page-%03d.jpg", number)
    }

    /// A bundle URL in `directory` named after `name`, with " 2", " 3", … added if that name is taken.
    /// Characters a file name can't hold are replaced.
    public static func availableURL(named name: String, in directory: URL) -> URL {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty || cleaned.hasPrefix(".") ? "Pages" : cleaned
        var candidate = directory.appendingPathComponent("\(base).\(pathExtension)", isDirectory: true)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(base) \(number).\(pathExtension)", isDirectory: true)
            number += 1
        }
        return candidate
    }

    /// The bundles directly inside `directory`, newest first. Unreadable ones are left out.
    public static func bundles(in directory: URL) -> [PageBundle] {
        let contents = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return contents
            .filter { $0.pathExtension == pathExtension }
            .compactMap { try? PageBundle(contentsOf: $0) }
            .sorted { $0.manifest.created > $1.manifest.created }
    }

    private static func isPlainFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && name != "." && name != ".."
    }
}

public enum PageBundleError: LocalizedError, Equatable {
    case missingManifest(URL)
    case unsupportedVersion(Int)
    case missingPage(String)
    case invalidPageFileName(String)
    case alreadyExists(URL)

    public var errorDescription: String? {
        switch self {
        case .missingManifest(let url): return "\(url.lastPathComponent) has no manifest.json."
        case .unsupportedVersion(let version): return "Page bundle version \(version) isn't supported."
        case .missingPage(let file): return "The page \(file) is missing from the bundle."
        case .invalidPageFileName(let file): return "“\(file)” isn't a file name inside the bundle."
        case .alreadyExists(let url): return "\(url.lastPathComponent) already exists."
        }
    }
}
