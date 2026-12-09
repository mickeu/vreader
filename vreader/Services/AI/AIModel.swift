// Purpose: A selectable AI model attached to a provider profile (minis-style
// model list). Mirrors the minis model concept — a model is a distinct id on
// a provider, with optional context-window / max-output-tokens / reasoning
// metadata, and a hidden flag so a deleted-away model can be kept out of the
// picker without losing it on the next refresh.
//
// The model list is stored on the ProviderProfile (`profile.models`), so it
// rides along with the profile's JSON persistence — no separate store.

import Foundation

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
        isCustom: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.contextWindow = contextWindow
        self.maxOutputTokens = maxOutputTokens
        self.supportsReasoning = supportsReasoning
        self.isHidden = isHidden
        self.isCustom = isCustom
    }
}
