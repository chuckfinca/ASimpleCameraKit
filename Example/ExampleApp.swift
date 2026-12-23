import ASimpleCameraKit
import ASimpleCameraKitUI
import SwiftUI

@main
struct ExampleApp: App {
    var body: some Scene {
        WindowGroup { ScansView() }
    }
}

struct ScansView: View {
    @State private var scans = PageBundle.bundles(in: .documentsDirectory)
    @State private var session = PageCaptureSession()
    @State private var isScanning = false
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            List(scans, id: \.url) { scan in
                NavigationLink(scan.url.deletingPathExtension().lastPathComponent) {
                    PageBundleView(bundle: scan)
                }
            }
            .overlay {
                if scans.isEmpty { Text("No scans yet").foregroundStyle(.secondary) }
            }
            .navigationTitle("Scans")
            .toolbar {
                Button("Scan", systemImage: "doc.viewfinder", action: startScanning)
            }
        }
        .fullScreenCover(isPresented: $isScanning) {
            PageScannerView(session: session, onCancel: cancel, onDone: save)
        }
        .alert("Couldn't save the scan", isPresented: .constant(saveError != nil)) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func startScanning() {
        session = PageCaptureSession()
        isScanning = true
    }

    private func cancel() {
        session.discardWorkingFiles()
        isScanning = false
    }

    private func save() {
        isScanning = false
        Task {
            do {
                let name = session.title.isEmpty ? "Scan" : session.title
                try await session.writeBundle(to: PageBundle.availableURL(named: name, in: .documentsDirectory))
                scans = PageBundle.bundles(in: .documentsDirectory)
            } catch {
                saveError = error.localizedDescription
            }
            session.discardWorkingFiles()
        }
    }
}
