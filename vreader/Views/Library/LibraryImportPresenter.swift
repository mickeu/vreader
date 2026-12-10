// Purpose: Presents the system Files picker for book import.
//
// `.fileImporter` is itself a sheet presentation. Stacking it onto the same
// view as the library's other seven `.sheet` modifiers made the picker fail
// to appear at all: tapping the import button toggled the binding but iOS
// presented nothing, so an import looked like a dead button. Hosting the
// picker in its own background view gives it a separate presenter.

import SwiftUI
import UniformTypeIdentifiers

struct LibraryImportPresenter: View {
    @Binding var isPresented: Bool
    let viewModel: LibraryViewModel

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .fileImporter(
                isPresented: $isPresented,
                allowedContentTypes: LibraryView.importableTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task { await viewModel.importFiles(urls) }
                case .failure(let error):
                    viewModel.setError(ErrorMessageAuditor.sanitize(error))
                }
            }
    }
}
