import SwiftUI

/// A blank sheet in a page's shape, standing in for a page image: with faint staff lines while it is read, with a
/// symbol when it can't be.
struct PagePlaceholder: View {
    enum Purpose {
        case loading
        case unreadable
    }

    let purpose: Purpose
    let style: PageThumbnailStyle

    var body: some View {
        sheet
            // A page's shape when nothing fixes the size (a bundle's pages one under another); fitted to a fixed frame.
            .aspectRatio(PaperPageSheet.pageAspectRatio, contentMode: .fit)
    }

    @ViewBuilder
    private var sheet: some View {
        switch purpose {
        case .loading:
            PaperPageSheet(style: style)
                .overlay {
                    if style.showsProgressWhileLoading { ProgressView() }
                }
        case .unreadable:
            Rectangle()
                .fill(style.paperColor)
                .overlay { unreadableSymbol }
        }
    }

    private var unreadableSymbol: some View {
        GeometryReader { proxy in
            Image(systemName: style.unreadableSymbol)
                .font(.system(size: max(10, min(proxy.size.width, proxy.size.height) * 0.38)))
                .foregroundStyle(style.symbolColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
