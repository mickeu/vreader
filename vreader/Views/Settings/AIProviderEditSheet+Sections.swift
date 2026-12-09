// Purpose: Form-section view builders for AIProviderEditSheet. Split
// out of the main sheet file (feature #50 WI-6b round-2 audit fix [2])
// to keep the parent under the ~300-line guideline. The sections need
// access to the sheet's @State properties, so they live in an extension
// on the same struct rather than as standalone Views — keeps the
// binding semantics ($kind, $baseURLText, etc.) identical to inline
// definitions.
//
// @coordinates-with: AIProviderEditSheet.swift, KindResetPolicy.swift

import SwiftUI

extension AIProviderEditSheet {

    // MARK: - Provider kind picker

    var kindSection: some View {
        Section("settings.provider.type") {
            Picker("settings.kind", selection: $kind) {
                ForEach(ProviderKind.allCases, id: \.self) { k in
                    Text(k.displayName).tag(k)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("editProviderKindPicker")
            .onChange(of: kind) { oldKind, newKind in
                // Pure value-based reset — no .onChange ordering
                // assumptions. KindResetPolicy compares the current
                // field text against the OLD kind's default in add-mode;
                // in edit-mode it always returns false because the
                // user's saved values are sticky (round-3 audit fix).
                // See KindResetPolicy.swift for the audit history.
                let inEditMode = existing != nil
                if KindResetPolicy.shouldReplaceBaseURL(
                    current: baseURLText, oldKind: oldKind, inEditMode: inEditMode
                ) {
                    baseURLText = newKind.defaultBaseURL.absoluteString
                    baseURLError = AISettingsViewModel.validateBaseURL(baseURLText)
                }
                if KindResetPolicy.shouldReplaceModel(
                    current: model, oldKind: oldKind, inEditMode: inEditMode
                ) {
                    model = newKind.defaultModel
                }
                resetTestResult()  // Feature #80: kind changed → stale test invalid.
            }
        }
    }

    // MARK: - Name

    var nameSection: some View {
        Section("settings.name") {
            TextField("settings.e.g.chatgpt.or.local.llama", text: $name)
                .autocorrectionDisabled()
                .accessibilityIdentifier("editProviderName")
        }
    }

    // MARK: - Endpoint + Sampling

    /// Feature #79: the muted "Default" chip shown beside an empty add-mode
    /// field (committed design `vreader-ai-provider-fields.jsx`). Signals the
    /// kind default will be used if left blank — no text to delete.
    var defaultTag: some View {
        Text("settings.default")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.secondary.opacity(0.15)))
    }

    @ViewBuilder
    var providerSection: some View {
        Section {
            HStack {
                Text("settings.base.url")
                    .foregroundStyle(.secondary)
                Spacer()
                // Feature #79: "Default" tag shown only in add-mode while the
                // field is empty (the kind default applies at Save).
                if isAddMode && baseURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    defaultTag.accessibilityIdentifier("editProviderBaseURLDefaultTag")
                }
                // Add-mode → kind default as the placeholder; edit-mode → none.
                TextField(
                    AIProviderEditSheet.placeholderBaseURL(isAddMode: isAddMode, kind: kind),
                    text: $baseURLText
                )
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .accessibilityIdentifier("editProviderBaseURL")
                    .onChange(of: baseURLText) { _, _ in
                        // Validate the EFFECTIVE URL (add-mode blank → kind
                        // default → no spurious "empty" error; edit-mode raw).
                        baseURLError = AISettingsViewModel.validateBaseURL(
                            AIProviderEditSheet.effectiveBaseURLText(
                                isAddMode: isAddMode, typed: baseURLText, kind: kind))
                        resetTestResult()  // Feature #80
                    }
            }
            if let error = baseURLError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("editProviderBaseURLError")
            }

            HStack {
                Text("settings.model")
                    .foregroundStyle(.secondary)
                Spacer()
                if isAddMode && model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    defaultTag.accessibilityIdentifier("editProviderModelDefaultTag")
                }
                TextField(
                    AIProviderEditSheet.placeholderModel(isAddMode: isAddMode, kind: kind),
                    text: $model
                )
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("editProviderModel")
                    .onChange(of: model) { _, _ in resetTestResult() }  // Feature #80
            }
        } header: {
            Text("settings.endpoint")
        } footer: {
            // Bug #185: per-kind hint explaining what path the app appends.
            // Without this, users entering full endpoint URLs get silent
            // doubled paths (e.g. `…/v1/chat/completions/chat/completions`).
            Text(kind.endpointPathHint)
                .accessibilityIdentifier("editProviderBaseURLHint")
        }

        Section("settings.sampling") {
            VStack(alignment: .leading) {
                HStack {
                    Text("settings.temperature")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "%.1f", temperature))
                        .monospacedDigit()
                }
                Slider(value: $temperature, in: 0.0...2.0, step: 0.1)
                    .accessibilityIdentifier("editProviderTemperature")
            }
            Stepper(
                "Max Tokens: \(maxTokens)",
                value: $maxTokens,
                in: 1...128_000,
                step: 256
            )
            .accessibilityIdentifier("editProviderMaxTokens")
            .onChange(of: maxTokens) { _, _ in resetTestResult() }  // Feature #80
        }
    }

    // MARK: - API key

    @ViewBuilder
    var apiKeySection: some View {
        Section("settings.api.key") {
            HStack {
                SecureField("ui.enter.api.key", text: $apiKey)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("editProviderAPIKey")
                    .onChange(of: apiKey) { _, _ in resetTestResult() }  // Feature #80
                if isAPIKeySaved {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel(Text("settings.api.key.saved"))
                }
            }

            // Bug #184: in add-mode the Save Key button was always disabled
            // (keychain-orphan prevention — see audit round-1 finding [4]).
            // The disabled button confused users who didn't notice the
            // caption2/tertiary hint. Hide the buttons row in add-mode and
            // show only a promoted (footnote/secondary) inline note so the
            // next action is unambiguous: "tap Save at the top".
            if let _ = existing {
                HStack {
                    Button("settings.save.key") {
                        Task { await saveKey() }
                    }
                    .disabled(apiKey.isEmpty)
                    .accessibilityIdentifier("editProviderSaveKeyButton")

                    if isAPIKeySaved {
                        Button("settings.delete.key", role: .destructive) {
                            Task { await deleteKey() }
                        }
                        .accessibilityIdentifier("editProviderDeleteKeyButton")
                    }
                }
            } else {
                // Feature #80: the key can be TESTED before Save now, so the
                // note points at the Connection section instead of "save first".
                Text("settings.saved.to.the.keychain.when.you.tap.save.but.you.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("editProviderSaveKeyNote")
            }
        }
    }

    // MARK: - Test Connection

    @ViewBuilder
    var testConnectionSection: some View {
        Section("settings.connection") {
            // Feature #80: Test Connection is available in BOTH modes, gated on
            // input completeness (`hasTestableKey` = a typed key OR a saved key),
            // running against the live form + the typed in-memory key — no
            // Save-and-reopen round-trip. (Was edit-mode + `isAPIKeySaved` only.)
            Button {
                Task { await runTest() }
            } label: {
                HStack {
                    if testInFlight {
                        ProgressView().padding(.trailing, 8)
                    }
                    Text("settings.test.connection")
                }
            }
            .disabled(testInFlight || !hasTestableKey)
            .accessibilityIdentifier("editProviderTestConnection")

            if !hasTestableKey {
                // No key yet → the button is disabled; tell the user what unlocks it.
                Text("settings.enter.an.api.key.above.to.test.no.need.to.save.f")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("editProviderTestConnectionNote")
            }

            if let result = testResultText {
                Text(result)
                    .font(.caption)
                    .foregroundStyle(result.hasPrefix("ui.connected") ? .green : .red)
                    .accessibilityIdentifier("editProviderTestResult")
            }
        }
    }

    // MARK: - Models (minis-style model list)

    private var visibleModels: [AIModel] {
        models.filter { !$0.isHidden }
    }

    private var hiddenModels: [AIModel] {
        models.filter { $0.isHidden }
    }

    @ViewBuilder
    var modelsSection: some View {
        Section {
            Button {
                Task { await refreshModels() }
            } label: {
                HStack {
                    Text(String(localized: "models.refresh"))
                    Spacer()
                    if isRefreshingModels {
                        ProgressView()
                    } else if models.isEmpty {
                        Text(String(localized: "models.refresh.hint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(isRefreshingModels)
            .accessibilityIdentifier("editProviderRefreshModels")

            if let msg = modelRefreshMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(visibleModels) { m in
                Button {
                    model = m.id
                    resetTestResult()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.resolvedDisplayName)
                            if m.contextWindow > 0 {
                                Text("\(m.contextWindow) tokens")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if model == m.id {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                        if m.isCustom {
                            Text(String(localized: "models.custom"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityIdentifier("editProviderModelRow_\(m.id)")
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await removeModel(m) }
                    } label: {
                        Label(String(localized: "models.delete"), systemImage: "trash")
                    }
                    Button {
                        Task { await toggleHidden(m) }
                    } label: {
                        Label(String(localized: "models.hide"), systemImage: "eye.slash")
                    }
                    .tint(.orange)
                }
            }

            Button {
                showAddModel = true
            } label: {
                Label(String(localized: "models.add"), systemImage: "plus.circle")
            }
            .accessibilityIdentifier("editProviderAddModel")

            if !hiddenModels.isEmpty {
                DisclosureGroup(String(localized: "models.hidden.header")) {
                    ForEach(hiddenModels) { m in
                        HStack {
                            Text(m.resolvedDisplayName)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(String(localized: "models.unhide")) {
                                Task { await toggleHidden(m) }
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                    }
                }
            }
        } header: {
            Text(String(localized: "models.header"))
        }
        .sheet(isPresented: $showAddModel) {
            addModelSheet
        }
    }

    private var addModelSheet: some View {
        NavigationStack {
            Form {
                Section(String(localized: "models.add")) {
                    TextField(String(localized: "models.id"), text: $newModelID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField(String(localized: "models.display.name"), text: $newModelDisplayName)
                    TextField(String(localized: "models.context.window"), text: $newModelContextWindow)
                        .keyboardType(.numberPad)
                    TextField(String(localized: "models.max.output"), text: $newModelMaxTokens)
                        .keyboardType(.numberPad)
                    Toggle(String(localized: "models.reasoning"), isOn: $newModelReasoning)
                }
            }
            .navigationTitle(String(localized: "models.add"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "annotations.cancel")) { showAddModel = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "booksource.save")) { addModel() }
                        .disabled(newModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func refreshModels() async {
        isRefreshingModels = true
        defer { isRefreshingModels = false }

        // Add mode: the profile is not saved yet, so persist through the
        // store would fail. Fetch directly against the typed form and keep
        // the result in @State — save() writes it once the profile is saved.
        if isAddMode {
            guard let url = URL(string: Self.effectiveBaseURLText(
                isAddMode: true, typed: baseURLText, kind: kind)) else {
                modelRefreshMessage = String(localized: "models.fetch.failed")
                return
            }
            let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else {
                modelRefreshMessage = String(localized: "models.no.api.key")
                return
            }
            let tmp = ProviderProfile(
                id: profileID, name: name, kind: kind, baseURL: url,
                model: model, temperature: temperature, maxTokens: maxTokens)
            do {
                let ids = try await ModelListService.fetchModelIDs(profile: tmp, apiKey: key)
                models = ModelListService.mergedModels(existing: models, fetchedIDs: ids)
                modelRefreshMessage = String(
                    format: NSLocalizedString("models.refresh.done", comment: ""),
                    ids.count, 0)
            } catch {
                modelRefreshMessage = String(localized: "models.fetch.failed")
            }
            return
        }

        // Edit mode: persist through the store so the list survives re-entry.
        switch await viewModel.refreshModels(for: profileID) {
        case .success(let added, let removed):
            modelRefreshMessage = String(
                format: NSLocalizedString("models.refresh.done", comment: ""),
                added, removed)
            models = viewModel.profiles.first(where: { $0.id == profileID })?.models ?? models
        case .keptExisting(let reason):
            modelRefreshMessage = reason
        }
    }

    private func addModel() {
        let id = newModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return }
        let m = AIModel(
            id: id,
            displayName: newModelDisplayName.trimmingCharacters(in: .whitespacesAndNewlines),
            contextWindow: Int(newModelContextWindow) ?? 0,
            maxOutputTokens: Int(newModelMaxTokens) ?? 0,
            supportsReasoning: newModelReasoning,
            isHidden: false,
            isCustom: true
        )
        Task {
            await viewModel.addCustomModel(m, to: profileID)
            models = viewModel.profiles.first(where: { $0.id == profileID })?.models ?? models
        }
        model = id
        newModelID = ""
        newModelDisplayName = ""
        newModelContextWindow = ""
        newModelMaxTokens = ""
        newModelReasoning = false
        showAddModel = false
    }

    private func removeModel(_ m: AIModel) async {
        await viewModel.removeModel(m.id, from: profileID)
        models = viewModel.profiles.first(where: { $0.id == profileID })?.models ?? models
    }

    private func toggleHidden(_ m: AIModel) async {
        await viewModel.toggleModelHidden(m.id, in: profileID)
        models = viewModel.profiles.first(where: { $0.id == profileID })?.models ?? models
    }

}
