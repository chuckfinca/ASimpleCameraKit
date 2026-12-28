import Combine
import CoreGraphics
import Foundation

/// The pages of one multi-page capture, in reading order: add, retake, delete, reorder, then write a page bundle.
///
/// A page takes its place in the order when it is added, before its photo has been processed, so pages taken or
/// picked in quick succession stay in the order they were added however long each takes. Photos are processed
/// one at a time off the main thread, which bounds memory when many full-size photos arrive at once.
@MainActor
public final class PageCaptureSession: ObservableObject {
    public struct Page: Identifiable, Sendable, Equatable {
        public let id: UUID
        public var source: PageSource
        public var state: State
        /// Whether the bundle gets the straightened page (when there is one) or the whole photo.
        public var usesStraightened: Bool

        public enum State: Sendable, Equatable {
            case processing
            case ready(ProcessedPage)
            case failed(String)
        }

        public var processed: ProcessedPage? {
            if case .ready(let processed) = state { return processed }
            return nil
        }

        /// The file that goes into the bundle, once processed.
        public var chosenFile: URL? {
            guard let processed else { return nil }
            return usesStraightened ? processed.straightenedFile ?? processed.photoFile : processed.photoFile
        }

        public var isStraightened: Bool {
            usesStraightened && processed?.straightenedFile != nil
        }
    }

    @Published public private(set) var pages: [Page] = []
    /// A name for the bundle; empty means none.
    @Published public var title: String = ""

    /// Where processed photos are kept until the bundle is written. Removed by `discardWorkingFiles()`.
    public let workingDirectory: URL

    /// Turns a photo into page files, off the main thread.
    public typealias Processor = @Sendable (PageInput, URL) throws -> ProcessedPage
    private let processor: Processor

    /// Each page's latest job; a retake replaces it, so an older job's result is dropped when it arrives.
    private var currentJobs: [UUID: UUID] = [:]
    private var lastJob: Task<Void, Never>?

    /// - Parameter processor: `PageImageProcessor.process(_:into:findPage:)` unless a test needs another.
    public init(workingDirectory: URL? = nil,
                processor: @escaping Processor = { try PageImageProcessor.process($0, into: $1) }) {
        self.processor = processor
        self.workingDirectory = workingDirectory
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("PageCapture-\(UUID().uuidString)", isDirectory: true)
    }

    public var isProcessing: Bool {
        pages.contains { $0.state == .processing }
    }

    public var readyPages: [Page] {
        pages.filter { $0.processed != nil }
    }

    // MARK: Changing the pages

    /// Adds a page at the end and starts processing it.
    @discardableResult
    public func addPage(_ input: PageInput, source: PageSource) -> Page.ID {
        let page = Page(id: UUID(), source: source, state: .processing, usesStraightened: true)
        pages.append(page)
        process(input, for: page.id)
        return page.id
    }

    /// A retake: the page keeps its place and gets the new photo. False if the page was deleted meanwhile.
    @discardableResult
    public func replacePage(_ id: Page.ID, with input: PageInput, source: PageSource) -> Bool {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return false }
        removeFiles(of: pages[index])
        pages[index].source = source
        pages[index].state = .processing
        pages[index].usesStraightened = true
        process(input, for: id)
        return true
    }

    public func deletePage(_ id: Page.ID) {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return }
        removeFiles(of: pages[index])
        currentJobs[id] = nil
        pages.remove(at: index)
    }

    /// Same meaning as `Array.move(fromOffsets:toOffset:)`, for SwiftUI's `onMove`.
    public func movePages(fromOffsets source: IndexSet, toOffset destination: Int) {
        pages.move(fromOffsets: source, toOffset: destination)
    }

    public func setUsesStraightened(_ usesStraightened: Bool, for id: Page.ID) {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[index].usesStraightened = usesStraightened
    }

    /// Straightens a page again with corners the user placed, and uses the straightened page. The page keeps
    /// showing its current image until the new one is ready. Unusable corners are ignored.
    public func setCorners(_ corners: PageCorners, for id: Page.ID) {
        guard corners.isUsable(), let processed = pages.first(where: { $0.id == id })?.processed else { return }
        let jobID = UUID()
        currentJobs[id] = jobID
        let directory = workingDirectory
        enqueue { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try PageImageProcessor.straighten(processed, with: corners, into: directory) }
            }.value
            self?.finishStraightening(pageID: id, jobID: jobID, replacing: processed, result: result)
        }
    }

    /// Returns once every page added so far has been processed.
    public func waitUntilProcessed() async {
        await lastJob?.value
    }

    // MARK: Writing

    /// Writes the processed pages, in order, as a bundle at `url`. Pages that failed are left out.
    @discardableResult
    public func writeBundle(to url: URL, created: Date = Date()) async throws -> PageBundle {
        await waitUntilProcessed()
        let pagesToWrite = pages.compactMap { page -> PageBundle.PageToWrite? in
            guard let file = page.chosenFile else { return nil }
            return PageBundle.PageToWrite(jpegFile: file, source: page.source, perspectiveCorrected: page.isStraightened)
        }
        guard !pagesToWrite.isEmpty else { throw PageCaptureError.noPages }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleTitle = trimmedTitle.isEmpty ? nil : trimmedTitle
        return try await Task.detached(priority: .userInitiated) {
            try PageBundle.write(pages: pagesToWrite, title: bundleTitle, created: created, to: url)
        }.value
    }

    public func discardWorkingFiles() {
        currentJobs.removeAll()
        pages.removeAll()
        try? FileManager.default.removeItem(at: workingDirectory)
    }

    // MARK: Processing

    private func process(_ input: PageInput, for pageID: Page.ID) {
        let jobID = UUID()
        currentJobs[pageID] = jobID
        let directory = workingDirectory
        let processor = processor
        enqueue { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try processor(input, directory) }
            }.value
            self?.finish(pageID: pageID, jobID: jobID, result: result)
        }
    }

    /// Runs `job` after every job before it, so photos are processed one at a time.
    private func enqueue(_ job: @escaping @MainActor () async -> Void) {
        let previous = lastJob
        lastJob = Task {
            await previous?.value
            await job()
        }
    }

    private func finishStraightening(pageID: Page.ID, jobID: UUID, replacing old: ProcessedPage,
                                     result: Result<ProcessedPage, Error>) {
        guard case .success(let straightened) = result else { return } // the page keeps what it had
        guard currentJobs[pageID] == jobID, let index = pages.firstIndex(where: { $0.id == pageID }),
              pages[index].processed == old else {
            if let file = straightened.straightenedFile { try? FileManager.default.removeItem(at: file) }
            return
        }
        currentJobs[pageID] = nil
        if let oldFile = old.straightenedFile { try? FileManager.default.removeItem(at: oldFile) }
        pages[index].state = .ready(straightened)
        pages[index].usesStraightened = true
    }

    private func finish(pageID: Page.ID, jobID: UUID, result: Result<ProcessedPage, Error>) {
        let isCurrent = currentJobs[pageID] == jobID
        guard isCurrent, let index = pages.firstIndex(where: { $0.id == pageID }) else {
            // Deleted or retaken while it was being processed.
            if case .success(let processed) = result { Self.removeFiles(of: processed) }
            return
        }
        currentJobs[pageID] = nil
        switch result {
        case .success(let processed): pages[index].state = .ready(processed)
        case .failure(let error): pages[index].state = .failed(error.localizedDescription)
        }
    }

    private func removeFiles(of page: Page) {
        if let processed = page.processed { Self.removeFiles(of: processed) }
    }

    private static func removeFiles(of processed: ProcessedPage) {
        try? FileManager.default.removeItem(at: processed.photoFile)
        if let straightened = processed.straightenedFile { try? FileManager.default.removeItem(at: straightened) }
    }
}

public enum PageCaptureError: LocalizedError, Equatable {
    case noPages

    public var errorDescription: String? {
        switch self {
        case .noPages: return "There are no pages to save."
        }
    }
}
