import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import ASimpleCameraKit

/// A full-screen capture of several pages: the camera, plus photos from the library or Files, then a review to
/// reorder, retake and delete. The pages collect in `session`; the caller writes the bundle on Done.
///
/// Without a camera (the simulator, or permission refused) it still works from Photos and Files.
public struct PageScannerView: View {
    @ObservedObject var session: PageCaptureSession
    let onCancel: () -> Void
    let onDone: () -> Void

    @StateObject private var camera: CameraService
    @State private var cameraState: CameraState = .starting
    @State private var retakingPageID: PageCaptureSession.Page.ID?
    @State private var isCapturing = false
    @State private var flash = false
    @State private var showsReview = false
    @State private var showsPhotoPicker = false
    @State private var showsFileImporter = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var importError: String?

    private enum CameraState: Equatable {
        case starting
        case ready
        case unavailable(String)
    }

    public init(session: PageCaptureSession, options: PageCaptureOptions = .standard,
                onCancel: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.session = session
        _camera = StateObject(wrappedValue: CameraService(photoResolution: options.photoResolution))
        self.onCancel = onCancel
        self.onDone = onDone
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                cameraArea
                if flash { Color.white.opacity(0.6).allowsHitTesting(false) }
            }
            if let retakingNumber { retakeBanner(pageNumber: retakingNumber) }
            bottomBar
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .task { await startCamera() }
        .onDisappear { Task { await camera.stopSession() } }
        .sheet(isPresented: $showsReview) {
            PageReviewView(session: session, onRetake: { id in
                retakingPageID = id
                showsReview = false
            }, onClose: { showsReview = false })
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photoSelection,
                      maxSelectionCount: retakingPageID == nil ? nil : 1,
                      selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
        .onChange(of: photoSelection) { items in
            guard !items.isEmpty else { return }
            photoSelection = []
            Task { await addPhotos(items) }
        }
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.image],
                      allowsMultipleSelection: retakingPageID == nil) { result in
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

    private var topBar: some View {
        HStack {
            Button("Cancel", action: onCancel)
            Spacer()
            Text(pageCountText).font(.headline).monospacedDigit()
            Spacer()
            Button("Done", action: onDone)
                .fontWeight(.semibold)
                .disabled(session.pages.isEmpty)
                .accessibilityIdentifier("pageScannerDone")
        }
        .padding(.horizontal)
        .frame(height: 44)
    }

    @ViewBuilder
    private var cameraArea: some View {
        switch cameraState {
        case .ready:
            CameraPreview(camera: camera)
        case .starting:
            ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .unavailable(let reason):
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
                .tint(.white)
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func retakeBanner(pageNumber: Int) -> some View {
        HStack {
            Text("Retaking page \(pageNumber)").font(.subheadline.weight(.semibold))
            Spacer()
            Button("Keep it") { retakingPageID = nil }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.yellow.opacity(0.25))
    }

    private var bottomBar: some View {
        HStack {
            Button { showsReview = true } label: { lastPageThumbnail }
                .disabled(session.pages.isEmpty)
                .accessibilityLabel("Review pages")
                .accessibilityIdentifier("reviewPages")
            Spacer()
            shutterButton
            Spacer()
            Menu {
                Button { showsPhotoPicker = true } label: { Label("Photo Library", systemImage: "photo.on.rectangle") }
                Button { showsFileImporter = true } label: { Label("Files", systemImage: "folder") }
            } label: {
                Image(systemName: "photo.on.rectangle.angled").font(.title2).frame(width: 60, height: 60)
            }
            .accessibilityLabel("Add from Photos or Files")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var lastPageThumbnail: some View {
        ZStack(alignment: .topTrailing) {
            if let last = session.pages.last {
                PageThumbnail(url: last.chosenFile, maxPixelSize: 180)
                    .frame(width: 48, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text("\(session.pages.count)")
                    .font(.caption2.bold()).monospacedDigit()
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor))
                    .offset(x: 6, y: -6)
            } else {
                RoundedRectangle(cornerRadius: 4).stroke(Color.secondary, lineWidth: 1).frame(width: 48, height: 60)
            }
        }
        .frame(width: 60, height: 60)
    }

    private var shutterButton: some View {
        Button(action: { Task { await capture() } }) {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4).frame(width: 72, height: 72)
                Circle().fill(Color.white).frame(width: 60, height: 60)
            }
        }
        .disabled(cameraState != .ready || isCapturing)
        .opacity(cameraState == .ready ? 1 : 0.3)
        .accessibilityLabel(retakingPageID == nil ? "Take page" : "Retake page")
    }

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

    private func startCamera() async {
        guard CameraService.hasBackCamera else {
            cameraState = .unavailable("No camera")
            return
        }
        do {
            try await camera.prepareSession()
            await camera.startSession()
            cameraState = .ready
        } catch {
            cameraState = .unavailable(error.localizedDescription)
        }
    }

    private func capture() async {
        isCapturing = true
        defer { isCapturing = false }
        withAnimation(.easeOut(duration: 0.15)) { flash = true }
        do {
            let data = try await camera.capturePhotoData()
            add(.data(data), source: .camera)
        } catch {
            importError = error.localizedDescription
        }
        withAnimation(.easeOut(duration: 0.15)) { flash = false }
    }

    /// In the order they were picked; loaded one after another so the pages keep that order.
    private func addPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                add(.data(data), source: .photos)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    /// Sorted by name, so "page 2" comes before "page 10"; the picker doesn't promise any order.
    private func addFiles(_ urls: [URL]) {
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for url in sorted {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            do {
                add(.data(try Data(contentsOf: url)), source: .files)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    /// A new page, or the page being retaken.
    private func add(_ input: PageInput, source: PageSource) {
        if let id = retakingPageID {
            session.replacePage(id, with: input, source: source)
            retakingPageID = nil
        } else {
            session.addPage(input, source: source)
        }
    }
}
