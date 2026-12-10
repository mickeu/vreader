// Purpose: Sheet for editing annotation content.
// Provides TextEditor with Save/Cancel actions.
//
// Note: feature #62 deleted the legacy `AnnotationListView` (its only
// former caller). This sheet is retained un-wired — out of scope for
// #62; a future note-edit affordance can adopt it.

import SwiftUI

/// Sheet for editing an annotation's content.
struct AnnotationEditSheet: View {
    let initialContent: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var content: String = ""

    var body: some View {
        NavigationStack {
            TextEditor(text: $content)
                .padding()
                .navigationTitle(Text(L10n.text("annotations.edit.annotation")))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.text("backup.cancel")) {
                            dismiss()
                        }
                        .accessibilityIdentifier("annotationEditCancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.text("booksource.save")) {
                            onSave(content)
                            dismiss()
                        }
                        .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("annotationEditSave")
                    }
                }
        }
        .onAppear {
            content = initialContent
        }
    }
}
