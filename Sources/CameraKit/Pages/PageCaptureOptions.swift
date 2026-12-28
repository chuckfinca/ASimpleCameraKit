/// Choices for a page capture, passed in by the app. One place to change them when tuning.
public struct PageCaptureOptions: Sendable, Equatable {
    /// The camera's photo size. Photos from the library or Files keep the size they have.
    public var photoResolution: PhotoResolution

    /// The most pages one capture takes; nil for no limit.
    public var maximumPages: Int?

    public init(photoResolution: PhotoResolution = .twelveMegapixels, maximumPages: Int? = nil) {
        self.photoResolution = photoResolution
        self.maximumPages = maximumPages
    }

    /// About 12 MP: far above the 3000 px floor for reading music, and quicker and lighter than 48 MP.
    public static let standard = PageCaptureOptions()
}
