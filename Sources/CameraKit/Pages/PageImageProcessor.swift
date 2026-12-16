import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Turns a photo of a page into a straightened, upright JPEG (PAGE_BUNDLE.md → page images).
///
/// Page finding is Vision's `VNDetectDocumentSegmentationRequest`; straightening is Core Image's
/// `CIPerspectiveCorrection`. Not `VNDocumentCameraViewController`: that is a closed screen of its own, which
/// can't take photos from the library or Files, can't run on a simulator, and leaves no way to keep the
/// unstraightened photo or to test the steps.
///
/// All work is synchronous and heavy; call it off the main thread.
public enum PageImageProcessor {
    /// JPEG quality of every written page (PAGE_BUNDLE.md).
    public static let jpegQuality = 0.9
    /// A page found covering less than this share of the photo is treated as a false find and ignored.
    public static let minimumPageAreaFraction: CGFloat = 0.15
    /// Below this Vision confidence a found page is ignored.
    public static let minimumConfidence: Float = 0.5

    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: Reading

    /// The image in `data` (JPEG, HEIC, PNG, …) with its orientation tag applied to the pixels, so the result is
    /// upright and carries no orientation of its own.
    public static func uprightImage(from data: Data) throws -> CIImage {
        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw PageImageError.unreadableImage
        }
        return normalized(image)
    }

    /// An image already decoded, with the orientation it should be shown in.
    public static func uprightImage(from cgImage: CGImage, orientation: CGImagePropertyOrientation) -> CIImage {
        normalized(CIImage(cgImage: cgImage).oriented(orientation))
    }

    /// Moved to the origin, and without the source's metadata (which still holds the old orientation tag).
    private static func normalized(_ image: CIImage) -> CIImage {
        image
            .transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
            .settingProperties([:])
    }

    // MARK: Finding the page

    /// The page's corners, or nil if no page was found with enough confidence and size.
    ///
    /// Always nil on the simulator: there the segmentation model answers with the bottom quarter of any image,
    /// even plain grey, at high confidence, while on Apple-silicon hardware it finds the page (FINDINGS in the
    /// piano app, 2026-12-16). Cropping to that would throw away most of the page.
    public static func detectPage(in image: CIImage) throws -> PageCorners? {
        #if targetEnvironment(simulator)
        return nil
        #else
        let request = VNDetectDocumentSegmentationRequest()
        let handler = VNImageRequestHandler(ciImage: image, options: [.ciContext: context])
        try handler.perform([request])
        guard let observation = request.results?.first, observation.confidence >= minimumConfidence else { return nil }
        let corners = pixelCorners(of: observation, in: image.extent)
        guard corners.area >= image.extent.width * image.extent.height * minimumPageAreaFraction else { return nil }
        return corners
        #endif
    }

    /// Vision's corners are 0…1 with the origin at the bottom left, as Core Image's are.
    private static func pixelCorners(of observation: VNRectangleObservation, in extent: CGRect) -> PageCorners {
        func pixel(_ point: CGPoint) -> CGPoint {
            CGPoint(x: extent.minX + point.x * extent.width, y: extent.minY + point.y * extent.height)
        }
        return PageCorners(topLeft: pixel(observation.topLeft), topRight: pixel(observation.topRight),
                           bottomRight: pixel(observation.bottomRight), bottomLeft: pixel(observation.bottomLeft))
    }

    // MARK: Straightening

    /// The page cut out and squared up. Its size follows the page's longer edges in the photo, so no detail is
    /// thrown away by scaling down.
    public static func correctPerspective(of image: CIImage, corners: PageCorners) -> CIImage {
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = image
        filter.topLeft = corners.topLeft
        filter.topRight = corners.topRight
        filter.bottomRight = corners.bottomRight
        filter.bottomLeft = corners.bottomLeft
        guard let output = filter.outputImage else { return image }
        return normalized(output)
    }

    // MARK: Writing

    /// Writes `image` as a JPEG at quality 0.9 in sRGB, at its full size and with no orientation tag.
    public static func writeJPEG(_ image: CIImage, to url: URL) throws {
        let integral = image.cropped(to: image.extent.integral)
        guard let cgImage = context.createCGImage(integral, from: integral.extent, format: .RGBA8, colorSpace: sRGB) else {
            throw PageImageError.couldNotRender
        }
        try writeJPEG(cgImage, to: url)
    }

    /// Through ImageIO rather than `CIContext.writeJPEGRepresentation`, so nothing but the quality is written:
    /// no metadata carried over from the source, and so no orientation tag.
    private static func writeJPEG(_ cgImage: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw PageImageError.couldNotWrite(url)
        }
        let options = [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary
        CGImageDestinationAddImage(destination, cgImage, options)
        guard CGImageDestinationFinalize(destination) else { throw PageImageError.couldNotWrite(url) }
    }

    /// A small image of a written page for lists, at most `maxPixelSize` on its long edge.
    public static func thumbnail(of url: URL, maxPixelSize: Int = 480) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    /// Straightens an already processed page again with corners the user placed. Reads the upright photo written
    /// by `process`, so the result is the same as if the page had been found there.
    public static func straighten(_ page: ProcessedPage, with corners: PageCorners, into directory: URL) throws -> ProcessedPage {
        guard let photo = CIImage(contentsOf: page.photoFile) else { throw PageImageError.unreadableImage }
        let upright = normalized(photo)
        let file = directory.appendingPathComponent("\(UUID().uuidString)-straightened.jpg", isDirectory: false)
        try writeJPEG(correctPerspective(of: upright, corners: corners), to: file)
        return ProcessedPage(photoFile: page.photoFile, straightenedFile: file, corners: corners,
                             photoPixelSize: page.photoPixelSize)
    }

    // MARK: The whole step

    /// Reads a photo, finds the page and writes the results into `directory`: always the upright photo, and the
    /// straightened page when one was found. `findPage` is `detectPage(in:)` except in tests.
    public static func process(_ input: PageInput, into directory: URL,
                               findPage: (CIImage) throws -> PageCorners? = detectPage(in:)) throws -> ProcessedPage {
        let upright: CIImage
        switch input {
        case .data(let data): upright = try uprightImage(from: data)
        case .image(let cgImage, let orientation): upright = uprightImage(from: cgImage, orientation: orientation)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString
        let photoFile = directory.appendingPathComponent("\(name)-photo.jpg", isDirectory: false)
        try writeJPEG(upright, to: photoFile)

        // A failed search leaves the photo as it is; it doesn't fail the page.
        guard let corners = try? findPage(upright) else {
            return ProcessedPage(photoFile: photoFile, straightenedFile: nil, corners: nil, photoPixelSize: upright.extent.size)
        }
        let straightenedFile = directory.appendingPathComponent("\(name)-straightened.jpg", isDirectory: false)
        try writeJPEG(correctPerspective(of: upright, corners: corners), to: straightenedFile)
        return ProcessedPage(photoFile: photoFile, straightenedFile: straightenedFile, corners: corners,
                             photoPixelSize: upright.extent.size)
    }
}

/// A photo to process: file data with its own orientation tag, or pixels with the orientation to show them in.
public enum PageInput: Sendable {
    case data(Data)
    case image(CGImage, CGImagePropertyOrientation)
}

/// The files written for one photo of a page.
public struct ProcessedPage: Sendable, Equatable {
    /// The upright photo, uncropped.
    public var photoFile: URL
    /// The page cut out and squared up, if a page was found.
    public var straightenedFile: URL?
    /// Where the page was found in the upright photo.
    public var corners: PageCorners?
    public var photoPixelSize: CGSize

    public init(photoFile: URL, straightenedFile: URL?, corners: PageCorners?, photoPixelSize: CGSize) {
        self.photoFile = photoFile
        self.straightenedFile = straightenedFile
        self.corners = corners
        self.photoPixelSize = photoPixelSize
    }
}

public enum PageImageError: LocalizedError, Equatable {
    case unreadableImage
    case couldNotRender
    case couldNotWrite(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage: return "The image couldn't be read."
        case .couldNotRender: return "The page couldn't be drawn."
        case .couldNotWrite(let url): return "\(url.lastPathComponent) couldn't be written."
        }
    }
}
