import SwiftUI

struct ContentView: View {
    let viewModel: LibraryViewModel
    let externalFileURLRouter: FileURLImportRouter
    var syncMonitor: SyncStatusMonitor?
    @State private var pendingFileURLs: [URL] = []
    @State private var isRouterReady = false

    init(viewModel: LibraryViewModel, syncMonitor: SyncStatusMonitor? = nil) {
        self.viewModel = viewModel
        self.syncMonitor = syncMonitor
        self.externalFileURLRouter = FileURLImportRouter(
            bookImporter: viewModel.importerForExternalURLRouting,
            reportUnknownExtension: { extensionName in
                let suffix = extensionName.isEmpty
                    ? L10n.text("import.file.extension.none")
                    : ".\(extensionName)"
                viewModel.setError(String(
                    localized: "import.file.unsupported \(suffix)"
                ))
            },
            reportImportError: { error in
                viewModel.setError(String(
                    localized: "import.file.failed \(ErrorMessageAuditor.sanitize(error))"
                ))
            }
        )
    }

    var body: some View {
        LibraryView(viewModel: viewModel, syncMonitor: syncMonitor)
            .accessibilityIdentifier("libraryView")
            .onAppear {
                isRouterReady = true
                pendingFileURLs.append(contentsOf: PendingFileURLQueue.drain())
                consumePendingFileURLs()
            }
            .onOpenURL(perform: handleIncomingURL)
            .onReceive(NotificationCenter.default.publisher(for: PendingFileURLQueue.didEnqueue)) { _ in
                guard isRouterReady else { return }
                pendingFileURLs.append(contentsOf: PendingFileURLQueue.drain())
                consumePendingFileURLs()
            }
    }

    /// A URL can arrive while SwiftUI is still constructing the root view.
    /// Queue it until the library view has appeared, then consume in order.
    private func handleIncomingURL(_ url: URL) {
        DiagLog.write("incoming url=\(url.lastPathComponent) isFile=\(url.isFileURL) scheme=\(url.scheme ?? "nil")")
        guard url.isFileURL else { return }
        pendingFileURLs.append(url)
        consumePendingFileURLs()
    }

    private func consumePendingFileURLs() {
        guard isRouterReady else { return }
        let urls = pendingFileURLs
        pendingFileURLs.removeAll()
        urls.forEach { externalFileURLRouter.dispatch($0) }
    }
}
