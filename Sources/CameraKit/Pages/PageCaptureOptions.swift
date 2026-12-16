/// Choices for a page capture, passed in by the app. One place to change them when tuning.
public struct PageCaptureOptions: Sendable, Equatable {
    /// The camera's photo size. Photos from the library or Files keep the size they have.
    public var photoResolution: PhotoResolution

    public init(photoResolution: PhotoResolution = .twelveMegapixels) {
        self.photoResolution = photoResolution
    }

    /// About 12 MP: far above the 3000 px floor for reading music, and quicker and lighter than 48 MP.
    public static let standard = PageCaptureOptions()
}
