// Purpose: Presents the system document picker for book import.
//
// Two SwiftUI-level approaches already failed on iOS 27 here:
//   * stacking `.fileImporter` onto the same view as the library's other
//     `.sheet` modifiers — the picker never appeared;
//   * hosting `.fileImporter` on its own background view — still nothing.
// So this presents UIKit's `UIDocumentPickerViewController` directly from the
// key window's top-most controller. `asCopy: true` hands us a sandbox copy,
// which also removes the security-scoped-access dance from the import path.

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LibraryImportPresenter: UIViewRepresentable {
    @Binding var isPresented: Bool
    let viewModel: LibraryViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented, viewModel: viewModel)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        context.coordinator.hostView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.hostView = uiView
        guard isPresented else { return }
        context.coordinator.presentIfNeeded()
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let isPresented: Binding<Bool>
        private let viewModel: LibraryViewModel
        weak var hostView: UIView?
        private weak var presentedPicker: UIDocumentPickerViewController?

        init(isPresented: Binding<Bool>, viewModel: LibraryViewModel) {
            self.isPresented = isPresented
            self.viewModel = viewModel
        }

        func presentIfNeeded() {
            guard presentedPicker == nil else { return }
            DiagLog.write("picker present attempt; hostWindow=\(hostView?.window != nil)")
            guard let presenter = Self.topViewController(from: hostView) else {
                DiagLog.write("picker FAILED: no top view controller")
                isPresented.wrappedValue = false
                viewModel.setError(L10n.text("import.picker.unavailable"))
                return
            }

            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: LibraryView.importableTypes,
                asCopy: true
            )
            picker.allowsMultipleSelection = true
            picker.delegate = self
            picker.modalPresentationStyle = .formSheet
            presentedPicker = picker
            presenter.present(picker, animated: true)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            DiagLog.write("picker picked \(urls.count)")
            presentedPicker = nil
            isPresented.wrappedValue = false
            guard !urls.isEmpty else { return }
            Task { await viewModel.importFiles(urls) }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            presentedPicker = nil
            isPresented.wrappedValue = false
        }

        private static func topViewController(from view: UIView?) -> UIViewController? {
            let window = view?.window ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first { $0.isKeyWindow }
            guard var controller = window?.rootViewController else { return nil }
            while let presented = controller.presentedViewController {
                controller = presented
            }
            return controller
        }
    }
}
