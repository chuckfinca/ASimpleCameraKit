import SwiftUI
import ASimpleCameraKit

/// A page bundle's pages one under another, in reading order.
public struct PageBundleView: View {
    let bundle: PageBundle
    @Environment(\.pageThumbnailStyle) private var thumbnailStyle

    public init(bundle: PageBundle) {
        self.bundle = bundle
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(Array(zip(bundle.manifest.pages.indices, bundle.pageURLs)), id: \.0) { index, url in
                    VStack(spacing: 4) {
                        PageThumbnail(url: url, maxPixelSize: 2048)
                            .pageThumbnailStyle(fullPageStyle)
                            .shadow(radius: 2)
                        Text(caption(for: index)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .navigationTitle(bundle.manifest.title ?? "Untitled")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A full page takes a moment to read, so a spinner shows over its sheet until it does.
    private var fullPageStyle: PageThumbnailStyle {
        var style = thumbnailStyle
        style.showsProgressWhileLoading = true
        return style
    }

    private func caption(for index: Int) -> String {
        let page = bundle.manifest.pages[index]
        return "Page \(index + 1) · \(page.source.displayName)\(page.perspectiveCorrected ? " · straightened" : "")"
    }
}
