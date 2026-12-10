// Purpose: Picker view for the selective-restore flow (#47 WI-6).
// Lists every book in the backup's manifest and lets the user tick
// the subset to materialize immediately. Unticked entries land as
// `.remoteOnly` rows the lazy-download coordinator (#47 WI-3) fetches
// on later tap.
//
// @coordinates-with: BackupViewModel.swift,
//   SelectiveRestoreCoordinator.swift,
//   WebDAVProvider.restoreSelectively (v3.11.29),
//   dev-docs/plans/20260503-feature-47-selective-picker-lazy-load.md

import SwiftUI

struct SelectiveRestorePicker: View {
    let backup: BackupMetadata
    let viewModel: BackupViewModel
    let persistence: PersistenceActor
    let dismiss: () -> Void

    @State private var selectedKeys: Set<String> = []
    @State private var hasLoaded = false

    var body: some View {
        Group {
            if viewModel.isLoadingManifest {
                ProgressView(L10n.text("backup.loading.manifest"))
                    .padding()
            } else if let manifest = viewModel.loadedManifest {
                manifestList(manifest: manifest)
            } else if let message = viewModel.errorMessage {
                ContentUnavailableView(
                    L10n.text("backup.cannot.load.picker"),
                    systemImage: "exclamationmark.icloud",
                    description: Text(message)
                )
            } else {
                ContentUnavailableView(
                    L10n.text("backup.no.manifest"),
                    systemImage: "questionmark.folder",
                    description: Text(L10n.text("backup.this.backup.doesn.t.carry.a.recoverable.book.lis"))
                )
            }
        }
        .navigationTitle(Text(L10n.text("backup.restore.selectively")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.text("backup.cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(format: L10n.text("backup.restore.selectedkeys.count", comment: ""), String(selectedKeys.count))) {
                    Task {
                        await viewModel.performSelectiveRestore(
                            backupId: backup.id,
                            selectedKeys: selectedKeys,
                            persistence: persistence
                        )
                        dismiss()
                    }
                }
                .disabled(viewModel.isRestoringSelectively || !hasLoaded)
            }
        }
        .task {
            if !hasLoaded {
                await viewModel.loadManifest(for: backup.id)
                hasLoaded = true
            }
        }
        .overlay {
            if viewModel.isRestoringSelectively {
                restoreOverlay
            }
        }
    }

    private func manifestList(manifest: [BackupLibraryEntry]) -> some View {
        List {
            Section {
                HStack {
                    Button(L10n.text("backup.select.all")) {
                        selectedKeys = Set(manifest.map(\.fingerprintKey))
                    }
                    Spacer()
                    Button(L10n.text("backup.clear")) {
                        selectedKeys = []
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Section {
                ForEach(manifest, id: \.fingerprintKey) { entry in
                    row(entry: entry)
                }
            } header: {
                Text(String(format: L10n.text("backup.manifest.count.books.in.backup.ticked.download.n", comment: ""), String(manifest.count)))
                    .font(.caption)
            }
        }
    }

    private func row(entry: BackupLibraryEntry) -> some View {
        let isOn = Binding<Bool>(
            get: { selectedKeys.contains(entry.fingerprintKey) },
            set: { newValue in
                if newValue {
                    selectedKeys.insert(entry.fingerprintKey)
                } else {
                    selectedKeys.remove(entry.fingerprintKey)
                }
            }
        )
        return Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title ?? L10n.text("book.untitled"))
                    .font(.body)
                    .lineLimit(1)
                if let author = entry.author {
                    Text(author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(String(format: L10n.text("backup.entry.format.uppercased.bytecountformatter.strin", comment: ""), entry.format.uppercased(), byteCountFormatter.string(fromByteCount: entry.byteCount)))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var restoreOverlay: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: viewModel.restoreProgress)
                    .frame(width: 220)
                Text(String(format: L10n.text("backup.restoring.selectedkeys.count.book.s.and.viewmode", comment: ""), String(selectedKeys.count), String((viewModel.loadedManifest?.count ?? 0) - selectedKeys.count)))
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(20)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var byteCountFormatter: ByteCountFormatter {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useKB, .useMB]
        f.countStyle = .file
        return f
    }
}
