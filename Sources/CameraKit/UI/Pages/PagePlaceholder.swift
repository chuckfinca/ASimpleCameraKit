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
        Rectangle()
            .fill(style.paperColor)
            .overlay { marks }
            // A page's shape when nothing fixes the size (a bundle's pages one under another); fitted to a fixed frame.
            .aspectRatio(PagePlaceholder.pageAspectRatio, contentMode: .fit)
    }

    /// Width over height of an A4 or Letter page, near enough.
    static let pageAspectRatio: CGFloat = 0.75

    @ViewBuilder
    private var marks: some View {
        switch purpose {
        case .loading:
            ZStack {
                if style.showsStaffLines { StaffLinesHint(color: style.staffLineColor) }
                if style.showsProgressWhileLoading { ProgressView() }
            }
        case .unreadable:
            GeometryReader { proxy in
                Image(systemName: style.unreadableSymbol)
                    .font(.system(size: max(10, min(proxy.size.width, proxy.size.height) * 0.38)))
                    .foregroundStyle(style.symbolColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// Two systems of five faint lines, where a page of music has its first staves.
private struct StaffLinesHint: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            let margin = size.width * 0.14
            // At least 1.5 pt apart, or a small thumbnail's five lines merge into one grey bar.
            let gap = max(1.5, size.height * 0.022)
            let thickness = max(0.5, gap * 0.2)
            for systemTop in [size.height * 0.18, size.height * 0.42] {
                for line in 0..<5 {
                    let y = systemTop + CGFloat(line) * gap
                    context.fill(Path(CGRect(x: margin, y: y, width: size.width - 2 * margin, height: thickness)), with: .color(color))
                }
            }
        }
    }
}
