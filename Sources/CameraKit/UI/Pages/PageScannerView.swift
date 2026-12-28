import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import ASimpleCameraKit

/// A full-screen capture of several pages: the shared camera screen (`CaptureCameraView`), plus photos from the
/// library or Files, then a review to reorder, retake and delete. The pages collect in `session`; the caller writes
/// the bundle on Done. The camera stays up for page after page.
///
/// It stays in portrait; in an app that rotates, that needs the app delegate to return
/// `InterfaceOrientationLock.supportedOrientations`.
/// Without a camera (the simulator, or permission refused) it still works from Photos and Files.
public struct PageScannerView: View {
    @ObservedObject var session: PageCaptureSession
    let onCancel: () -> Void
    let onDone: () -> Void
    private let maximumPages: Int?

    @StateObject private var camera: CameraService
    /// Set when the camera couldn't start; the screen then offers Photos and Files.
    @State private var cameraUnavailableReason: String?
    @State private var retakingPageID: PageCaptureSession.Page.ID?
    @State private var showsReview = false
    @State private var showsPhotoPicker = false
    @State private var showsFileImporter = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var importError: String?
    /// Large photos, or those still in iCloud, take a while.
    @State private var isLoadingPhotos = false

    public init(session: PageCaptureSession, options: PageCaptureOptions = .standard,
                onCancel: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.session = session
        _camera = StateObject(wrappedValue: CameraService(photoResolution: options.photoResolution))
        maximumPages = options.maximumPages
        self.onCancel = onCancel
        self.onDone = onDone
    }

    public var body: some View {
        ZStack {
            CaptureCameraView(
                cameraService: camera,
                style: cameraStyle,
                accessories: [
                    .topLeading: AnyView(addFromLibraryMenu),
                    .bottomLeading: AnyView(reviewButton),
                    .bottomTrailing: AnyView(doneButton),
                ],
                onCapture: { photo in add(.data(photo.data), source: .camera) },
                onCancel: onCancel,
                onFailToStart: { error in cameraUnavailableReason = Self.reason(for: error) },
                onFailToCapture: { error in importError = error.localizedDescription })
            .ignoresSafeArea()

            if let cameraUnavailableReason { cameraUnavailable(reason: cameraUnavailableReason) }
            if let retakingNumber { retakeBanner(pageNumber: retakingNumber) }
            if isLoadingPhotos { LoadingOverlay(message: "Adding photos…") }
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showsReview) {
            PageReviewView(session: session, onRetake: { id in
                retakingPageID = id
                showsReview = false
            }, onClose: { showsReview = false })
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photoSelection,
                      maxSelectionCount: retakingNumber == nil ? roomLeft.map { max($0, 1) } : 1,
                      selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
        .onChange(of: photoSelection) { items in
            guard !items.isEmpty else { return }
            photoSelection = []
            Task { await addPhotos(items) }
        }
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.image],
                      allowsMultipleSelection: retakingNumber == nil) { result in
            switch result {
            case .success(let urls): addFiles(urls)
            case .failure(let error): importError = error.localizedDescription
            }
        }
        .alert("Couldn't add the page", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    // MARK: Parts

    /// The shared camera's default look, with the scanner's own words.
    private var cameraStyle: CaptureCameraStyle {
        var style = CaptureCameraStyle()
        style.shutter.accessibilityLabel = retakingNumber == nil ? "Take page" : "Retake page"
        return style
    }

    private func cameraUnavailable(reason: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.largeTitle).foregroundStyle(.secondary)
            Text(reason).font(.headline)
            Text("You can still add pages from Photos or Files.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Button { showsPhotoPicker = true } label: { Label("Photos", systemImage: "photo.on.rectangle") }
                Button { showsFileImporter = true } label: { Label("Files", systemImage: "folder") }
            }
            .buttonStyle(.bordered)
        }
        .foregroundStyle(.white)
        .tint(.white)
        .multilineTextAlignment(.center)
        .padding()
    }

    /// Below the cancel button, so it doesn't cover the camera's controls.
    private func retakeBanner(pageNumber: Int) -> some View {
        VStack {
            HStack {
                Text("Retaking page \(pageNumber)").font(.subheadline.weight(.semibold))
                Spacer()
                Button("Keep it") { retakingPageID = nil }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .foregroundStyle(.white)
            .tint(.yellow)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.5)))
            .padding(.horizontal, 20)
            .padding(.top, 48)
            Spacer()
        }
    }

    // The accessories below are hosted by the camera screen apart from this view, so they set their own colours.

    private var addFromLibraryMenu: some View {
        Menu {
            Button { showsPhotoPicker = true } label: { Label("Photo Library", systemImage: "photo.on.rectangle") }
            Button { showsFileImporter = true } label: { Label("Files", systemImage: "folder") }
        } label: {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.gray.opacity(0.7)))
        }
        .accessibilityLabel("Add from Photos or Files")
    }

    private var reviewButton: some View {
        Button { showsReview = true } label: { lastPageThumbnail }
            .disabled(session.pages.isEmpty)
            .accessibilityLabel("Review pages")
            .accessibilityValue(pageCountText)
            .accessibilityIdentifier("reviewPages")
    }

    private var doneButton: some View {
        Button("Done", action: onDone)
            .font(.headline)
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white))
            .opacity(canFinish ? 1 : 0.4)
            .disabled(!canFinish)
            .accessibilityIdentifier("pageScannerDone")
    }

    private var lastPageThumbnail: some View {
        ZStack(alignment: .topTrailing) {
            if let last = session.pages.last {
                PageThumbnail(url: last.chosenFile, maxPixelSize: 180)
                    .frame(width: 48, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text("\(session.pages.count)")
                    .font(.caption2.bold()).monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor))
                    .offset(x: 6, y: -6)
            } else {
                RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.6), lineWidth: 1).frame(width: 48, height: 60)
            }
        }
        .frame(width: 60, height: 60)
    }

    private var canFinish: Bool { !session.pages.isEmpty && !isLoadingPhotos }

    private var roomLeft: Int? { maximumPages.map { max($0 - session.pages.count, 0) } }

    private var pageCountText: String {
        switch session.pages.count {
        case 0: return "No pages"
        case 1: return "1 page"
        case let count: return "\(count) pages"
        }
    }

    private var retakingNumber: Int? {
        retakingPageID.flatMap { id in session.pages.firstIndex { $0.id == id } }.map { $0 + 1 }
    }

    // MARK: Actions

    /// Shown on the screen in place of the camera.
    private static func reason(for error: Error) -> String {
        (error as? CameraError) == .cameraUnavailable ? "No camera" : error.localizedDescription
    }

    /// In the order they were picked; loaded one after another so the pages keep that order.
    private func addPhotos(_ items: [PhotosPickerItem]) async {
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }
        var missing = 0
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                guard add(.data(data), source: .photos) else { return }
            } else {
                missing += 1
            }
        }
        if missing > 0 { importError = missing == 1 ? "1 photo couldn't be loaded." : "\(missing) photos couldn't be loaded." }
    }

    /// Sorted by name, so "page 2" comes before "page 10"; the picker doesn't promise any order.
    private func addFiles(_ urls: [URL]) {
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for url in sorted {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            do {
                guard add(.data(try Data(contentsOf: url)), source: .files) else { return }
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    /// A new page, or the page being retaken. False, saying so, once there is no room for another.
    @discardableResult
    private func add(_ input: PageInput, source: PageSource) -> Bool {
        if let id = retakingPageID {
            retakingPageID = nil
            // Deleted in the review meanwhile, it is a new page like any other.
            if session.replacePage(id, with: input, source: source) { return true }
        }
        if let maximumPages, session.pages.count >= maximumPages {
            importError = "\(maximumPages) pages is the most at once."
            return false
        }
        session.addPage(input, source: source)
        return true
    }
}
