import SwiftUI
import ASimpleCameraKit

/// A page bundle's pages one under another, in reading order.
public struct PageBundleView: View {
    let bundle: PageBundle

    public init(bundle: PageBundle) {
        self.bundle = bundle
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(Array(zip(bundle.manifest.pages.indices, bundle.pageURLs)), id: \.0) { index, url in
                    VStack(spacing: 4) {
                        PageThumbnail(url: url, maxPixelSize: 2048)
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

    private func caption(for index: Int) -> String {
        let page = bundle.manifest.pages[index]
        return "Page \(index + 1) · \(page.source.displayName)\(page.perspectiveCorrected ? " · straightened" : "")"
    }
}
