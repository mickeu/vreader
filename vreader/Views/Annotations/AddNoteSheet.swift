// Purpose: Sheet for adding a new annotation note with multi-line text input.
// Shows the selected text as context and provides a TextEditor for the note.
//
// @coordinates-with: TXTReaderContainerView.swift, MDReaderContainerView.swift

import SwiftUI

/// Sheet for creating an annotation with a multi-line text editor (bug #49).
struct AddNoteSheet: View {
    let selectedText: String
    @Binding var noteText: String
    let onSave: () -> Void
    let onCancel: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if !selectedText.isEmpty {
                    Text(String(format: L10n.text("annotations.selectedtext.prefix.200", comment: ""), String(selectedText.prefix(200))))
                        .font(.subheadline)
                        .italic()
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .padding(.horizontal)
                        .padding(.top, 8)
                }

                TextEditor(text: $noteText)
                    .padding(.horizontal, 12)
                    .accessibilityIdentifier("addNoteTextEditor")
            }
            .navigationTitle(Text(L10n.text("annotations.add.note")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("backup.cancel")) {
                        onCancel()
                        dismiss()
                    }
                    .accessibilityIdentifier("addNoteCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("booksource.save")) {
                        onSave()
                        dismiss()
                    }
                    .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("addNoteSave")
                }
            }
        }
    }
}
