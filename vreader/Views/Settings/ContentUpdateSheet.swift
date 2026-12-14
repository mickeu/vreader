// Purpose: the 「检查更新」 sheet behind the version row in Settings.
//
// The content pack only replaces files that are shipped as content (the Foliate
// engine bundle today), so nothing here can change behaviour mid-read: a new
// version is activated on disk and the next reader open picks it up. That is why
// the footer says so — a reader who just tapped the row should know the update
// is real without expecting the page in front of them to change.

import SwiftUI

struct ContentUpdateSheet: View {

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = ContentUpdateManager.shared
    @State private var checking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(L10n.text("content.update.app.version"), Self.appVersion)
                    row(L10n.text("content.update.content.version"),
                        manager.activeVersion ?? L10n.text("content.update.builtin"))
                }

                Section {
                    content
                } footer: {
                    Text(L10n.text("content.update.footer"))
                }
            }
            .navigationTitle(L10n.text("content.update.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("content.update.close")) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch manager.phase {
        case .idle:
            Button(L10n.text("content.update.check")) { run() }
                .disabled(checking)
        case .unconfigured:
            Text(L10n.text("content.update.unconfigured"))
                .foregroundStyle(.secondary)
        case .checking:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L10n.text("content.update.checking"))
                }
                // The sheet can be closed and reopened while a check runs; the
                // manager keeps going, so the button stays visible and inert
                // rather than disappearing.
                Button(L10n.text("content.update.check")) {}
                    .disabled(true)
            }
        case .upToDate(let version):
            Text(String(format: L10n.text("content.update.up.to.date %@"), version))
                .foregroundStyle(.secondary)
        case .downloading(let completed, let total):
            VStack(alignment: .leading, spacing: 8) {
                Text(String(
                    format: L10n.text("content.update.downloading %lld %lld"),
                    Int64(completed),
                    Int64(total)
                ))
                ProgressView(value: Double(completed), total: Double(max(total, 1)))
                Button(L10n.text("content.update.check")) {}
                    .disabled(true)
            }
        case .installing:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L10n.text("content.update.installing"))
                }
                Button(L10n.text("content.update.check")) {}
                    .disabled(true)
            }
        case .ready(let version):
            Text(String(format: L10n.text("content.update.ready %@"), version))
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(String(format: L10n.text("content.update.failed %@"), message))
                .foregroundStyle(.red)
        }
    }

    private func run() {
        checking = true
        Task {
            await manager.checkForUpdate()
            checking = false
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    private static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }
}
