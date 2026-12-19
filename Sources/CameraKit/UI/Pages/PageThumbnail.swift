import SwiftUI
import ASimpleCameraKit

/// A page image read from disk off the main thread, at most `maxPixelSize` on its long edge. Until it is read, a
/// blank sheet that the image fades in over; if it can't be read, the sheet with a symbol, never a spinner left
/// turning. Skinned with `.pageThumbnailStyle(_:)`. Images are kept in memory (`PageThumbnailLoader`), so one seen
/// before shows at once.
public struct PageThumbnail: View {
    let url: URL?
    let maxPixelSize: Int

    @Environment(\.pageThumbnailStyle) private var style
    @State private var phase: Phase

    public enum Phase: Equatable {
        case loading
        case loaded(UIImage)
        case unreadable(PageThumbnailFailure)

        public init(_ load: PageThumbnailLoad) {
            switch load {
            case .image(let image): self = .loaded(image)
            case .unreadable(let failure): self = .unreadable(failure)
            }
        }
    }

    public init(url: URL?, maxPixelSize: Int = 480) {
        self.url = url
        self.maxPixelSize = maxPixelSize
        let cached = url.flatMap { PageThumbnailLoader.cachedImage(of: $0, maxPixelSize: maxPixelSize) }
        _phase = State(initialValue: cached.map(Phase.loaded) ?? .loading)
    }

    public var body: some View {
        content
            .animation(.easeInOut(duration: style.fadeDuration), value: phase)
            // Runs again each time the thumbnail appears, so a read cut short (a row scrolled away) or a file that
            // was unreadable is tried again; a cached image costs a file date and no decoding.
            .task(id: TaskID(url: url, maxPixelSize: maxPixelSize)) {
                let url = url, size = maxPixelSize
                let load = await Task.detached(priority: .userInitiated) {
                    PageThumbnailLoader.load(url, maxPixelSize: size)
                }.value
                let next = Phase(load)
                if next != phase { phase = next }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            PagePlaceholder(purpose: .loading, style: style).transition(.opacity)
        case .loaded(let image):
            Image(uiImage: image).resizable().scaledToFit().transition(.opacity)
        case .unreadable:
            PagePlaceholder(purpose: .unreadable, style: style).transition(.opacity)
        }
    }

    private struct TaskID: Equatable {
        let url: URL?
        let maxPixelSize: Int
    }
}
