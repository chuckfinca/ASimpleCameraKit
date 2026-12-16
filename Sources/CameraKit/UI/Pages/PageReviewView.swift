import SwiftUI
import ASimpleCameraKit

/// The pages of a capture in order: name it, drag to reorder, swipe to delete, retake, or choose between the
/// straightened page and the whole photo.
public struct PageReviewView: View {
    @ObservedObject var session: PageCaptureSession
    let onRetake: (PageCaptureSession.Page.ID) -> Void
    let onClose: () -> Void
    @State private var adjustingPage: AdjustedPage?

    private struct AdjustedPage: Identifiable {
        let id: PageCaptureSession.Page.ID
        let processed: ProcessedPage
    }

    public init(session: PageCaptureSession,
                onRetake: @escaping (PageCaptureSession.Page.ID) -> Void,
                onClose: @escaping () -> Void) {
        self.session = session
        self.onRetake = onRetake
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Title (optional)", text: $session.title)
                        .submitLabel(.done)
                        .accessibilityIdentifier("pageBundleTitle")
                }
                Section {
                    ForEach(Array(session.pages.enumerated()), id: \.element.id) { index, page in
                        PageRow(number: index + 1, page: page, session: session, onRetake: onRetake,
                                onAdjustCorners: { adjustingPage = page.processed.map { AdjustedPage(id: page.id, processed: $0) } })
                    }
                    .onMove(perform: session.movePages)
                    .onDelete { offsets in
                        offsets.map { session.pages[$0].id }.forEach(session.deletePage)
                    }
                } header: {
                    Text(session.pages.count == 1 ? "1 page" : "\(session.pages.count) pages")
                } footer: {
                    Text("Hold and drag a page to move it. Swipe left to delete.")
                }
            }
            .fullScreenCover(item: $adjustingPage) { adjusting in
                PageCornerEditor(page: adjusting.processed, onDone: { corners in
                    session.setCorners(corners, for: adjusting.id)
                    adjustingPage = nil
                }, onCancel: { adjustingPage = nil })
            }
            .navigationTitle("Pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) { Button("Done", action: onClose) }
            }
        }
    }
}

private struct PageRow: View {
    let number: Int
    let page: PageCaptureSession.Page
    @ObservedObject var session: PageCaptureSession
    let onRetake: (PageCaptureSession.Page.ID) -> Void
    let onAdjustCorners: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            PageThumbnail(url: page.chosenFile, maxPixelSize: 240)
                .frame(width: 60, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text("Page \(number)").font(.body.weight(.medium))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button { onRetake(page.id) } label: { Label("Retake", systemImage: "camera") }
                if page.processed != nil {
                    Button(action: onAdjustCorners) { Label("Adjust corners", systemImage: "crop") }
                }
                if page.processed?.straightenedFile != nil {
                    Button {
                        session.setUsesStraightened(!page.usesStraightened, for: page.id)
                    } label: {
                        if page.usesStraightened {
                            Label("Use whole photo", systemImage: "photo")
                        } else {
                            Label("Use straightened page", systemImage: "doc.viewfinder")
                        }
                    }
                }
                Button(role: .destructive) { session.deletePage(page.id) } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Page \(number) options")
        }
    }

    private var detail: String {
        switch page.state {
        case .processing:
            return "Processing…"
        case .failed(let message):
            return message
        case .ready(let processed):
            let kind = processed.straightenedFile == nil ? "No page edge found" : page.usesStraightened ? "Straightened" : "Whole photo"
            return "\(kind) · \(page.source.displayName)"
        }
    }
}

extension PageSource {
    var displayName: String {
        switch self {
        case .camera: return "Camera"
        case .photos: return "Photos"
        case .files: return "Files"
        }
    }
}
