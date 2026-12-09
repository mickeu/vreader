// Purpose: A selectable AI model attached to a provider profile (minis-style
// model list). Mirrors the minis model concept — a model is a distinct id on
// a provider, with optional context-window / max-output-tokens / reasoning
// metadata, and a hidden flag so a deleted-away model can be kept out of the
// picker without losing it on the next refresh.
//
// The model list is stored on the ProviderProfile (`profile.models`), so it
// rides along with the profile's JSON persistence — no separate store.

import Foundation

/// Model input/output capabilities (minis-style modalities).
enum ModelModality: String, Codable, Sendable, CaseIterable, Hashable {
    case textInput = "text_input"
    case imageInput = "image_input"
    case pdfInput = "pdf_input"
    case audioInput = "audio_input"
    case videoInput = "video_input"
    case textOutput = "text_output"
    case imageOutput = "image_output"
    case audioOutput = "audio_output"
    case videoOutput = "video_output"
}

/// A selectable model on an AI provider.
struct AIModel: Codable, Sendable, Equatable, Identifiable, Hashable {
    /// The exact model id the provider/relay expects (e.g. "gpt-4o-mini").
    let id: String

    /// Optional human label; falls back to `id` when empty.
    var displayName: String

    /// Provider token context window, 0 = unknown.
    var contextWindow: Int

    /// Provider max output tokens, 0 = unknown.
    var maxOutputTokens: Int

    /// Whether the model supports a reasoning/thinking mode.
    var supportsReasoning: Bool

    /// Input/output capabilities. Empty = text-only (text_input + text_output).
    var modalities: Set<ModelModality>

    /// Hidden models stay in the list but are filtered out of pickers.
    var isHidden: Bool

    /// True when the user added this model by hand (never removed by refresh).
    var isCustom: Bool

    var resolvedDisplayName: String {
        displayName.isEmpty ? id : displayName
    }

    init(
        id: String,
        displayName: String = "",
        contextWindow: Int = 0,
        maxOutputTokens: Int = 0,
        supportsReasoning: Bool = false,
        isHidden: Bool = false,
        isCustom: Bool = false,
        modalities: Set<ModelModality> = []
    ) {
        self.id = id
        self.displayName = displayName
        self.contextWindow = contextWindow
        self.maxOutputTokens = maxOutputTokens
        self.supportsReasoning = supportsReasoning
        self.isHidden = isHidden
        self.isCustom = isCustom
        self.modalities = modalities
    }

    /// Inferred capabilities from the model id (minis name-pattern rules).
    /// A model with an empty `modalities` set is treated as text-in/text-out.
    static func inferModalities(id: String) -> Set<ModelModality> {
        let lower = id.lowercased()
        var set: Set<ModelModality> = [.textInput, .textOutput]
        if lower.contains("whisper") || lower.contains("tts") || lower.contains("audio") || lower.contains("speech") {
            set.insert(.audioOutput)
        }
        if lower.contains("dall-e") || lower.contains("imagen") || lower.contains("flash-image") || lower.contains("image") {
            set.insert(.imageOutput)
        }
        if lower.contains("veo") || lower.contains("sora") || lower.contains("video") {
            set.insert(.videoOutput)
        }
        if lower.contains("vision") || lower.contains("vl-") || lower.contains("gpt-4o") || lower.contains("gemini") {
            set.insert(.imageInput)
        }
        if lower.contains("whisper") || lower.contains("speech-to-text") {
            set.insert(.audioInput)
        }
        return set
    }
}
