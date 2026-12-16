import SwiftUI
import ASimpleCameraKit

/// A page image read from disk off the main thread, at most `maxPixelSize` on its long edge.
public struct PageThumbnail: View {
    let url: URL?
    let maxPixelSize: Int

    @State private var image: UIImage?

    public init(url: URL?, maxPixelSize: Int = 480) {
        self.url = url
        self.maxPixelSize = maxPixelSize
    }

    public var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Rectangle().fill(Color.secondary.opacity(0.15))
                ProgressView()
            }
        }
        .task(id: url) {
            image = nil
            guard let url else { return }
            let size = maxPixelSize
            let cgImage = await Task.detached(priority: .userInitiated) {
                PageImageProcessor.thumbnail(of: url, maxPixelSize: size)
            }.value
            image = cgImage.map { UIImage(cgImage: $0) }
        }
    }
}
