import SwiftUI

/// A blank sheet of paper in the style's paper colour, with two systems of faint staff lines where a page of music has
/// its first staves (unless the style hides them). It fills the frame it is given; give it a page's shape with
/// `PaperPageSheet.pageAspectRatio`. `PageThumbnail` shows it while a page is read; an app can show it anywhere it
/// wants the same quiet page, such as a launch screen or a loading page.
public struct PaperPageSheet: View {
    let style: PageThumbnailStyle

    public init(style: PageThumbnailStyle = .standard) {
        self.style = style
    }

    /// Width over height of an A4 or Letter page, near enough.
    public static let pageAspectRatio: CGFloat = 0.75

    public var body: some View {
        Rectangle()
            .fill(style.paperColor)
            .overlay {
                if style.showsStaffLines { StaffLinesHint(color: style.staffLineColor) }
            }
    }
}

public extension View {
    /// The look of a sheet of paper lying on the screen: corners rounded by `cornerRadius`, a hairline edge, and a
    /// hint of shadow `shadowRadius` across. Without the edge the light paper all but vanishes on a light background.
    func paperSheetEdge(cornerRadius: CGFloat = 2, shadowRadius: CGFloat = 1.5) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.08), radius: shadowRadius, y: shadowRadius * 2 / 3)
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
