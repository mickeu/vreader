// Purpose: Fetch a provider's model list (minis-style "Refresh").
//
// Mirrors the minis model-list contract: a refresh ADDS ids the provider now
// lists, and REMOVES ids it no longer lists — except models the user added by
// hand (`isCustom`), which survive every refresh. A fetch that fails, returns
// nothing, or returns a partial page keeps the existing list (merge semantics
// handled by the caller via `mergedModels`).

import Foundation

/// A minimal model-list response: `{"data":[{"id":"..."}, ...]}`.
private struct ModelListResponse: Decodable {
    struct Item: Decodable { let id: String }
    let data: [Item]
}

enum ModelListError: Error, LocalizedError {
    case badURL
    case nonHTTP(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .badURL: return L10n.text("error.model.list.url")
        case .nonHTTP(let code): return String(format: L10n.text("error.model.list.http", comment: ""), code)
        case .empty: return L10n.text("error.model.list.empty")
        }
    }
}

enum ModelListService {
    /// Builds the `GET /models` request for a profile's kind.
    static func modelListRequest(
        profile: ProviderProfile,
        apiKey: String
    ) throws -> URLRequest {
        let path: String
        switch profile.kind {
        case .openAICompatible: path = "models"
        case .anthropicNative: path = "v1/models"
        }
        guard let endpoint = URL(string: profile.baseURL.absoluteString + "/" + path) else {
            throw ModelListError.badURL
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        switch profile.kind {
        case .openAICompatible:
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        case .anthropicNative:
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }
        return request
    }

    /// Fetches raw model ids from the provider.
    static func fetchModelIDs(
        profile: ProviderProfile,
        apiKey: String,
        session: URLSession = .shared
    ) async throws -> [String] {
        let request = try modelListRequest(profile: profile, apiKey: apiKey)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ModelListError.nonHTTP(-1)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ModelListError.nonHTTP(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(ModelListResponse.self, from: data)
        return decoded.data.map(\.id)
    }

    /// Merges the provider's current id list into the existing models.
    ///
    /// - ids the provider now lists are ADDED (metadata empty; the picker
    ///   falls back to the id as display name).
    /// - existing `isCustom` models are ALWAYS kept.
    /// - existing non-custom models whose id the provider no longer lists are
    ///   REMOVED, matching minis's refresh semantics.
    static func mergedModels(existing: [AIModel], fetchedIDs: [String]) -> [AIModel] {
        let fetched = Set(fetchedIDs)
        let custom = existing.filter { $0.isCustom }
        let refreshed = fetchedIDs.map { id -> AIModel in
            if let prior = existing.first(where: { $0.id == id }) {
                // Keep user edits (display name / hidden) across refreshes.
                var m = prior
                m.isCustom = false
                return m
            }
            return AIModel(id: id, modalities: AIModel.inferModalities(id: id))
        }
        // De-duplicate by id, custom models win.
        var byID: [String: AIModel] = [:]
        for m in custom { byID[m.id] = m }
        for m in refreshed { byID[m.id] = m }
        return byID.values.sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }
    }
}
