import Foundation

/// Where a page's image came from.
public enum PageSource: String, Codable, Sendable, CaseIterable {
    case camera
    case photos
    case files
}

/// The contents of a page bundle's `manifest.json` (PAGE_BUNDLE.md).
public struct PageBundleManifest: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var created: Date
    public var title: String?
    /// In reading order.
    public var pages: [Page]

    public struct Page: Codable, Equatable, Sendable {
        /// A file name inside the bundle, such as `page-001.jpg`.
        public var file: String
        public var source: PageSource
        public var perspectiveCorrected: Bool

        public init(file: String, source: PageSource, perspectiveCorrected: Bool) {
            self.file = file
            self.source = source
            self.perspectiveCorrected = perspectiveCorrected
        }
    }

    public init(version: Int = PageBundleManifest.currentVersion, created: Date, title: String?, pages: [Page]) {
        self.version = version
        self.created = created
        self.title = title
        self.pages = pages
    }

    private enum CodingKeys: String, CodingKey {
        case version, created, title, pages
    }

    /// Written by hand so a missing title is `"title": null`, as the format requires, not a missing key.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(created, forKey: .created)
        try container.encode(title, forKey: .title)
        try container.encode(pages, forKey: .pages)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        created = try container.decode(Date.self, forKey: .created)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        pages = try container.decode([Page].self, forKey: .pages)
    }

    // MARK: JSON

    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decode(from data: Data) throws -> PageBundleManifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = parseISO8601(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                        debugDescription: "Not an ISO 8601 date: \(text)"))
            }
            return date
        }
        return try decoder.decode(PageBundleManifest.self, from: data)
    }

    /// Other writers of the format (the transcription harness) may add fractional seconds; both are read.
    private static func parseISO8601(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }
}
