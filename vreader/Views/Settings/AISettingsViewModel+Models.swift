// Purpose: Model-list operations for a provider profile (minis-style).
//
// Each operation mutates `profile.models` through the same `updateProfile`
// path the editor uses, so the actor-isolated store stays the single writer.
// `refreshModels` implements minis's refresh contract: add newly-listed ids,
// drop ids the provider no longer lists, never drop hand-added (`isCustom`)
// models, and keep the existing list on any failure.

import Foundation

extension AISettingsViewModel {

    /// Result of a model-list refresh, surfaced to the picker's footer line.
    enum ModelRefreshResult {
        case success(added: Int, removed: Int)
        case keptExisting(reason: String)
    }

    /// Fetches the provider's `/models` list and merges it into the profile.
    func refreshModels(for profileID: UUID) async -> ModelRefreshResult {
        guard let profile = profiles.first(where: { $0.id == profileID }) else {
            return .keptExisting(reason: String(localized: "models.profile.missing"))
        }
        let apiKey: String
        do {
            guard let key = try keychainService.readAPIKey(forProfile: profileID),
                  !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .keptExisting(reason: String(localized: "models.no.api.key"))
            }
            apiKey = key
        } catch {
            return .keptExisting(reason: String(localized: "models.key.read.failed"))
        }

        let ids: [String]
        do {
            ids = try await ModelListService.fetchModelIDs(profile: profile, apiKey: apiKey)
        } catch {
            return .keptExisting(reason: String(localized: "models.fetch.failed"))
        }
        guard !ids.isEmpty else {
            return .keptExisting(reason: String(localized: "models.fetch.empty"))
        }

        let before = Set(profile.models.filter { !$0.isCustom }.map(\.id))
        var updated = profile
        updated.models = ModelListService.mergedModels(existing: profile.models, fetchedIDs: ids)
        await updateProfile(updated)

        let after = Set(updated.models.filter { !$0.isCustom }.map(\.id))
        let added = after.subtracting(before).count
        let removed = before.subtracting(after).count
        return .success(added: added, removed: removed)
    }

    /// Adds a hand-added model (never removed by refresh).
    func addCustomModel(_ model: AIModel, to profileID: UUID) async {
        guard let profile = profiles.first(where: { $0.id == profileID }) else { return }
        var updated = profile
        if let idx = updated.models.firstIndex(where: { $0.id == model.id }) {
            updated.models[idx] = model
        } else {
            updated.models.append(model)
        }
        await updateProfile(updated)
    }

    /// Removes a model from the profile's list.
    func removeModel(_ modelID: String, from profileID: UUID) async {
        guard let profile = profiles.first(where: { $0.id == profileID }) else { return }
        var updated = profile
        updated.models.removeAll { $0.id == modelID }
        await updateProfile(updated)
    }

    /// Toggles a model's hidden flag (hidden models are filtered out of pickers).
    func toggleModelHidden(_ modelID: String, in profileID: UUID) async {
        guard let profile = profiles.first(where: { $0.id == profileID }),
              let idx = profile.models.firstIndex(where: { $0.id == modelID }) else { return }
        var updated = profile
        updated.models[idx].isHidden.toggle()
        await updateProfile(updated)
    }
}
