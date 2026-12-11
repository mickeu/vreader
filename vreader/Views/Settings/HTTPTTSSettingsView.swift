// Purpose: Settings UI for configuring HTTP-based TTS providers.
// Allows users to set API endpoint, key, voice, and provider type.
//
// Key decisions:
// - Stores config via @AppStorage for persistence.
// - API key stored in Keychain via KeychainService for security.
// - Test connection button validates config before saving.
// - Provider picker: Azure or Custom endpoint.
//
// @coordinates-with: HTTPTTSConfig.swift, HTTPTTSProvider.swift

import SwiftUI

/// Settings view for HTTP TTS provider configuration.
struct HTTPTTSSettingsView: View {

    @State private var endpoint: String = ""
    @State private var apiKey: String = ""
    @State private var voice: String = "en-US-JennyNeural"
    @State private var providerType: ProviderSelection = .azure
    @State private var azureRegion: String = "eastus"
    @State private var customHeaders: String = ""
    @State private var customBodyTemplate: String = ""
    @State private var validationMessage: String?
    @State private var isValid: Bool?

    private let keychain = KeychainService()
    private static let keychainAccount = "com.vreader.httpTTS.apiKey"
    private static let configKey = "httpTTSConfig"

    enum ProviderSelection: String, CaseIterable {
        case azure
        case custom

        /// Shown in the picker. The raw value stays a stable storage key; the
        /// label is localized, so Chinese builds do not display "Custom".
        var displayKey: String {
            switch self {
            case .azure: "settings.tts.provider.azure"
            case .custom: "settings.tts.provider.custom"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
            GlassSettingsSection(title: L10n.text("settings.provider")) {
                Picker(L10n.text("booksource.type"), selection: $providerType) {
                    ForEach(ProviderSelection.allCases, id: \.self) { type in
                        Text(L10n.text(type.displayKey)).tag(type)
                    }
                }
                .glassSettingsRow()

                TextField(L10n.text("settings.api.endpoint"), text: $endpoint)
                    .textContentType(.URL)
                    .autocapitalization(.none)
                    .accessibilityIdentifier("httpTTSEndpoint")
                    .glassSettingsRow()

                SecureField(L10n.text("settings.api.key"), text: $apiKey)
                    .textContentType(.password)
                    .accessibilityIdentifier("httpTTSApiKey")
                    .glassSettingsRow()

                TextField(L10n.text("settings.voice.id"), text: $voice)
                    .autocapitalization(.none)
                    .accessibilityIdentifier("httpTTSVoice")
                    .glassSettingsRow()
            }

            if providerType == .azure {
                GlassSettingsSection(title: L10n.text("settings.azure.settings")) {
                    TextField(L10n.text("settings.region"), text: $azureRegion)
                        .autocapitalization(.none)
                        .accessibilityIdentifier("httpTTSAzureRegion")
                        .glassSettingsRow()
                }
            }

            if providerType == .custom {
                GlassSettingsSection(title: L10n.text("settings.custom.api.settings")) {
                    TextField(L10n.text("booksource.custom.headers.json"), text: $customHeaders)
                        .autocapitalization(.none)
                        .accessibilityIdentifier("httpTTSCustomHeaders")
                        .glassSettingsRow()

                    TextField(L10n.text("settings.body.template"), text: $customBodyTemplate)
                        .autocapitalization(.none)
                        .accessibilityIdentifier("httpTTSCustomBody")
                        .glassSettingsRow()

                    Text(L10n.text("settings.use.text.and.voice.as.placeholders"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .glassSettingsRow()
                }
            }

            GlassSettingsSection {
                Button(L10n.text("settings.validate.save")) {
                    validateAndSave()
                }
                .accessibilityIdentifier("httpTTSSaveButton")
                .glassSettingsRow()

                if let message = validationMessage {
                    Label(
                        message,
                        systemImage: isValid == true ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .foregroundStyle(isValid == true ? .green : .red)
                    .font(.caption)
                    .glassSettingsRow()
                }
            }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(Text(L10n.text("settings.http.tts.settings")))
        .onAppear { loadConfig() }
    }

    // MARK: - Config Management

    private func buildConfig() -> HTTPTTSConfig {
        let provider: TTSProviderType
        switch providerType {
        case .azure:
            provider = .azure(region: azureRegion)
        case .custom:
            let headers = parseHeaders(customHeaders)
            provider = .custom(headers: headers, bodyTemplate: customBodyTemplate)
        }

        return HTTPTTSConfig(
            endpoint: endpoint,
            apiKey: apiKey,
            voice: voice,
            provider: provider
        )
    }

    private func validateAndSave() {
        let config = buildConfig()
        let result = config.validate()

        switch result {
        case .valid:
            saveConfig(config)
            validationMessage = L10n.text("settings.http.tts.configuration.saved")
            isValid = true
        case .invalid(let error):
            validationMessage = validationErrorMessage(error)
            isValid = false
        }
    }

    private func saveConfig(_ config: HTTPTTSConfig) {
        // Save API key to Keychain
        try? keychain.saveString(config.apiKey, forAccount: Self.keychainAccount)

        // Save config (without API key) to UserDefaults
        var configForStorage = config
        configForStorage.apiKey = "" // Don't store API key in UserDefaults
        if let data = try? JSONEncoder().encode(configForStorage) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
        }
    }

    private func loadConfig() {
        // Load config from UserDefaults
        if let data = UserDefaults.standard.data(forKey: Self.configKey),
           let config = try? JSONDecoder().decode(HTTPTTSConfig.self, from: data) {
            endpoint = config.endpoint
            voice = config.voice

            switch config.provider {
            case .azure(let region):
                providerType = .azure
                azureRegion = region
            case .custom(let headers, let bodyTemplate):
                providerType = .custom
                customHeaders = headersToString(headers)
                customBodyTemplate = bodyTemplate
            }
        }

        // Load API key from Keychain
        apiKey = (try? keychain.readString(forAccount: Self.keychainAccount)) ?? ""
    }

    private func parseHeaders(_ string: String) -> [String: String] {
        guard let data = string.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return dict
    }

    private func headersToString(_ headers: [String: String]) -> String {
        guard !headers.isEmpty,
              let data = try? JSONEncoder().encode(headers),
              let string = String(data: data, encoding: .utf8)
        else { return "" }
        return string
    }

    private func validationErrorMessage(_ error: ConfigValidationError) -> String {
        switch error {
        case .emptyEndpoint:
            return L10n.text("settings.api.endpoint.url.is.required")
        case .emptyAPIKey:
            return L10n.text("settings.api.key.is.required")
        case .emptyVoice:
            return L10n.text("settings.voice.id.is.required")
        case .invalidEndpointURL:
            return L10n.text("settings.api.endpoint.is.not.a.valid.url")
        }
    }
}
