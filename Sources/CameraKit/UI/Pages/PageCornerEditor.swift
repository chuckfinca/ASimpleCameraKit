import SwiftUI
import ASimpleCameraKit

/// Drag the four corners of the page over the whole photo; Done straightens it to them.
/// Starts from the corners found, or from the whole photo when none were found.
public struct PageCornerEditor: View {
    let page: ProcessedPage
    let onDone: (PageCorners) -> Void
    let onCancel: () -> Void

    @State private var corners: PageCorners
    @State private var photo: UIImage?
    /// Where the dragged corner was when the drag began, so it moves with the finger instead of jumping under it.
    @State private var dragStart: CGPoint?

    /// Seen as a 24 pt ring, touched anywhere in 44 pt.
    private static let handleTouchSize: CGFloat = 44
    private static let handleRingSize: CGFloat = 24

    public init(page: ProcessedPage, onDone: @escaping (PageCorners) -> Void, onCancel: @escaping () -> Void) {
        self.page = page
        self.onDone = onDone
        self.onCancel = onCancel
        _corners = State(initialValue: page.corners ?? .whole(page.photoPixelSize))
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                GeometryReader { geometry in
                    let fitted = FittedImage(pixelSize: page.photoPixelSize, viewSize: geometry.size)
                    ZStack(alignment: .topLeading) {
                        if let photo {
                            Image(uiImage: photo).resizable()
                                .frame(width: fitted.frame.width, height: fitted.frame.height)
                                .offset(x: fitted.frame.minX, y: fitted.frame.minY)
                        } else {
                            ProgressView().frame(width: geometry.size.width, height: geometry.size.height)
                        }
                        outline(in: fitted)
                        ForEach(Corner.allCases, id: \.self) { corner in
                            handle(corner, in: fitted)
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                    .coordinateSpace(name: Self.space)
                }
                // Room for the handles when a corner sits on the photo's edge.
                .padding(Self.handleTouchSize / 2)
                HStack {
                    Button("Whole photo") { corners = .whole(page.photoPixelSize) }
                    if let found = page.corners, found != corners {
                        Spacer()
                        Button("As found") { corners = found }
                    }
                }
                .padding(.horizontal)
                Text(corners.isUsable() ? "Drag the corners onto the page's corners." : "The corners cross. Move them apart.")
                    .font(.footnote)
                    .foregroundStyle(corners.isUsable() ? Color.secondary : Color.red)
                    .padding(.bottom)
            }
            .background(Color(white: 0.1).ignoresSafeArea())
            .navigationTitle("Page corners")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDone(corners) }
                        .disabled(!corners.isUsable())
                        .accessibilityIdentifier("pageCornersDone")
                }
            }
        }
        // Dark like the scanner, so the photo stands out and the bar's text reads on the dark ground.
        .environment(\.colorScheme, .dark)
        .task {
            let url = page.photoFile
            let image = await Task.detached(priority: .userInitiated) {
                PageImageProcessor.thumbnail(of: url, maxPixelSize: 2048)
            }.value
            photo = image.map { UIImage(cgImage: $0) }
        }
    }

    private static let space = "pagePhoto"

    private func outline(in fitted: FittedImage) -> some View {
        Path { path in
            path.addLines(Corner.allCases.map { fitted.viewPoint(forPixel: $0.point(of: corners)) })
            path.closeSubpath()
        }
        .stroke(corners.isUsable() ? Color.accentColor : Color.red, lineWidth: 2)
        .allowsHitTesting(false)
    }

    private func handle(_ corner: Corner, in fitted: FittedImage) -> some View {
        let center = fitted.viewPoint(forPixel: corner.point(of: corners))
        return Circle()
            .strokeBorder(Color.white, lineWidth: 3)
            .background(Circle().fill(Color.accentColor.opacity(0.35)))
            .frame(width: Self.handleRingSize, height: Self.handleRingSize)
            .frame(width: Self.handleTouchSize, height: Self.handleTouchSize)
            .contentShape(Rectangle())
            .position(center)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                    .onChanged { drag in
                        let start = dragStart ?? center
                        dragStart = start
                        let moved = CGPoint(x: start.x + drag.translation.width, y: start.y + drag.translation.height)
                        corner.set(fitted.pixel(forViewPoint: moved), in: &corners)
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .accessibilityElement()
            .accessibilityLabel("\(corner.name) corner")
            .accessibilityIdentifier("pageCorner-\(corner)")
    }

    private enum Corner: CaseIterable {
        case topLeft, topRight, bottomRight, bottomLeft

        func point(of corners: PageCorners) -> CGPoint {
            switch self {
            case .topLeft: corners.topLeft
            case .topRight: corners.topRight
            case .bottomRight: corners.bottomRight
            case .bottomLeft: corners.bottomLeft
            }
        }

        func set(_ point: CGPoint, in corners: inout PageCorners) {
            switch self {
            case .topLeft: corners.topLeft = point
            case .topRight: corners.topRight = point
            case .bottomRight: corners.bottomRight = point
            case .bottomLeft: corners.bottomLeft = point
            }
        }

        var name: String {
            switch self {
            case .topLeft: "Top left"
            case .topRight: "Top right"
            case .bottomRight: "Bottom right"
            case .bottomLeft: "Bottom left"
            }
        }
    }
}
