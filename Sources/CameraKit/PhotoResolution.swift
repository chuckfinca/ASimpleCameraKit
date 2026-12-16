import CoreMedia

/// How large a photo the camera is asked for. The size is chosen by AVFoundation at capture
/// (`maxPhotoDimensions`), not by scaling down afterwards, so a smaller choice also saves capture time and memory.
public enum PhotoResolution: Sendable, Equatable {
    /// AVFoundation's default; no size is asked for.
    case standard
    /// About 12 MP (4032 × 3024 on iPhones): the smallest supported size at least 4000 px on its long edge.
    case twelveMegapixels
    /// The largest size the camera's active format supports (48 MP on recent iPhones).
    case maximum
    /// The smallest supported size whose long edge reaches this many pixels; never asks for less than 3000.
    case longEdge(Int)

    /// No page photo is asked for below this long edge (PAGE_BUNDLE.md).
    public static let minimumLongEdge = 3000

    /// The size to ask for, from the active format's `supportedMaxPhotoDimensions`; nil for `.standard` or an
    /// empty list. When nothing reaches the target, the largest supported size.
    public func dimensions(from supported: [CMVideoDimensions]) -> CMVideoDimensions? {
        let target: Int
        switch self {
        case .standard: return nil
        case .maximum: return supported.max(by: { $0.pixelCount < $1.pixelCount })
        case .twelveMegapixels: target = 4000
        case .longEdge(let pixels): target = max(pixels, Self.minimumLongEdge)
        }
        let reaching = supported.filter { $0.longEdge >= target }
        return reaching.min(by: { $0.pixelCount < $1.pixelCount })
            ?? supported.max(by: { $0.pixelCount < $1.pixelCount })
    }
}

extension CMVideoDimensions {
    var pixelCount: Int { Int(width) * Int(height) }
    var longEdge: Int { Int(max(width, height)) }
}
