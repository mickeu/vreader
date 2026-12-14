// Purpose: Settings UI for managing content replacement rules.
// List view with add/edit/delete, enable/disable toggles.
//
// Key decisions:
// - Uses SwiftData @Query for live updates.
// - Drag-to-reorder via .onMove modifier.
// - Inline toggle for enable/disable.
// - Sheet for add/edit form.
//
// @coordinates-with: ContentReplacementRule.swift, ReplacementTransform.swift

import SwiftUI
import SwiftData

struct ReplacementRulesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ContentReplacementRule.order) private var rules: [ContentReplacementRule]
    @State private var showingAddSheet = false
    @State private var editingRule: ContentReplacementRule?

    /// Bug #231 / GH #957 (post-feature-#54 rewrite). Feature #54 (WI-4)
    /// removed the Native/Unified Reading Mode picker entirely, and (WI-7)
    /// wired content replacement rules into the native Markdown reader via
    /// `MDFileLoader`'s transform chain. The previous banner ("Switch from
    /// the reader's Settings → Reading Mode") pointed users at a deleted
    /// control and its "only when reading in Unified mode" premise was
    /// stale for MD. The rewritten copy states the post-#54 reality: rules
    /// apply automatically when reading Markdown and EPUB today (feature #54
    /// Phase D-1 wired EPUB via `EPUBReplacementJS` on both the Readium and the
    /// legacy WKWebView engines); AZW3 / TXT support is pending; PDF is not
    /// supported. Pinned as a static constant so
    /// `ReplacementRulesViewBannerTests` can regression-guard the copy
    /// without inspecting the view tree. Update the test in lockstep with
    /// any copy change.
    static var nativeModeBannerText: String {
        L10n.text("settings.replacement.rules.availability")
    }

    var body: some View {
        List {
            // Bug #128 (original) + bug #231 (post-#54 rewrite): surface
            // where replacement rules apply so users don't silently
            // configure rules that won't take effect. Post-feature-#54,
            // native Markdown applies rules automatically (WI-7 wired
            // `MDFileLoader` through `ReplacementTransform`); EPUB / AZW3 /
            // TXT support is pending Phase D / feature #42; PDF is not
            // supported. Rendered as plain secondary prose rather than a card:
            // it is a coverage caveat and should not compete with the rules
            // list for attention.
            Label {
                Text(Self.nativeModeBannerText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)

            if rules.isEmpty {
                ContentUnavailableView(
                    L10n.text("settings.no.replacement.rules"),
                    systemImage: "text.magnifyingglass",
                    description: Text(L10n.text("settings.add.rules.to.fix.ocr.errors.or.customize.display"))
                )
            } else {
                GlassSettingsSection {
                    // `.onDelete`/`.onMove` only exist on ForEach — attaching
                    // them to the glass container was a compile error.
                    ForEach(rules) { rule in
                        ReplacementRuleRow(rule: rule) { editingRule = rule }
                            .glassSettingsRow()
                    }
                    .onDelete(perform: deleteRules)
                    .onMove(perform: moveRules)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(Text(L10n.text("settings.replacement.rules")))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text(L10n.text("accessibility.add.replacement.rule")))
                .accessibilityIdentifier("replacementRulesAddButton")
            }
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            ReplacementRuleEditSheet(rule: nil) { newRule in
                modelContext.insert(newRule)
            }
        }
        .sheet(item: $editingRule) { rule in
            ReplacementRuleEditSheet(rule: rule) { _ in
                // Updates happen in-place via SwiftData
            }
        }
    }

    private func deleteRules(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(rules[index])
        }
    }

    private func moveRules(from source: IndexSet, to destination: Int) {
        var mutableRules = rules
        mutableRules.move(fromOffsets: source, toOffset: destination)
        for (index, rule) in mutableRules.enumerated() {
            rule.order = index
        }
    }
}

// MARK: - Row View

private struct ReplacementRuleRow: View {
    @Bindable var rule: ContentReplacementRule
    let onOpen: () -> Void

    var body: some View {
        HStack {
            // The switch owns its own tap area; everything else in the row is
            // the edit target. A row-wide `onTapGesture` would fire under the
            // switch too, so opening the editor meant fighting the toggle.
            Toggle("", isOn: $rule.enabled)
                .labelsHidden()
                .toggleStyle(.switch)

            Button(action: onOpen) {
                labelBody
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
        }
        .padding(.vertical, 2)
    }

    /// Everything except the switch: the row's edit target.
    private var labelBody: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.label.isEmpty ? rule.pattern : rule.label)
                    .font(.body)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if rule.isRegex {
                        Text(L10n.text("settings.regex"))
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15))
                            .cornerRadius(3)
                    }
                    Text(String(format: L10n.text("settings.rule.pattern.rule.replacement", comment: ""), rule.pattern, rule.replacement))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if rule.isGlobal {
                Text(L10n.text("settings.global"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Edit Sheet

private struct ReplacementRuleEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let rule: ContentReplacementRule?
    let onSave: (ContentReplacementRule) -> Void

    @State private var pattern: String
    @State private var replacement: String
    @State private var isRegex: Bool
    @State private var label: String
    @State private var scopeKey: String
    @State private var enabled: Bool

    init(rule: ContentReplacementRule?, onSave: @escaping (ContentReplacementRule) -> Void) {
        self.rule = rule
        self.onSave = onSave
        _pattern = State(initialValue: rule?.pattern ?? "")
        _replacement = State(initialValue: rule?.replacement ?? "")
        _isRegex = State(initialValue: rule?.isRegex ?? false)
        _label = State(initialValue: rule?.label ?? "")
        _scopeKey = State(initialValue: rule?.scopeKey ?? "")
        _enabled = State(initialValue: rule?.enabled ?? true)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                GlassSettingsSection(title: L10n.text("settings.pattern")) {
                    TextField(L10n.text("settings.search.pattern"), text: $pattern)
                        .font(.system(.body, design: .monospaced))
                        .glassSettingsRow()
                    Toggle(L10n.text("settings.regular.expression"), isOn: $isRegex)
                        .glassSettingsRow()
                }

                GlassSettingsSection(title: L10n.text("settings.replacement")) {
                    TextField(L10n.text("settings.replace.with"), text: $replacement)
                        .font(.system(.body, design: .monospaced))
                        .glassSettingsRow()
                }

                GlassSettingsSection(title: L10n.text("settings.options")) {
                    TextField(L10n.text("settings.label.optional"), text: $label)
                        .glassSettingsRow()
                    Toggle(L10n.text("settings.enabled"), isOn: $enabled)
                        .glassSettingsRow()
                }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(rule == nil ? L10n.text("settings.add.rule") : L10n.text("settings.edit.rule"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("backup.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("booksource.save")) {
                        save()
                        dismiss()
                    }
                    .disabled(pattern.isEmpty)
                }
            }
        }
    }

    private func save() {
        if let existing = rule {
            existing.pattern = pattern
            existing.replacement = replacement
            existing.isRegex = isRegex
            existing.label = label
            existing.scopeKey = scopeKey
            existing.enabled = enabled
        } else {
            let newRule = ContentReplacementRule(
                pattern: pattern,
                replacement: replacement,
                isRegex: isRegex,
                scopeKey: scopeKey,
                enabled: enabled,
                label: label
            )
            onSave(newRule)
        }
    }
}
