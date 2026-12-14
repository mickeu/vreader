import Testing
import Foundation
#if canImport(UIKit)
import UIKit
#endif
@testable import vreader
@Suite("ReaderSettingsStore") @MainActor struct ReaderSettingsStoreTests {
    private func makeStore() -> ReaderSettingsStore {
        ReaderSettingsStore(defaults: UserDefaults(suiteName: "RSS-\(UUID().uuidString)")!)
    }
    @Test func defaultTypography() { let s = makeStore(); #expect(s.typography.fontSize == 16) } // Bug #290
    #if canImport(UIKit)
    @Test func uiFontForSystemFamily() { #expect(makeStore().uiFont.pointSize == 16) }
    @Test func lineSpacingPoints() {
        var s = makeStore(); s.typography.fontSize = 20; s.typography.lineSpacing = 1.6
        #expect(abs(s.lineSpacingPoints - 12.0) < 0.01)
    }
    @Test func mdRenderConfigReflectsSettings() {
        var s = makeStore(); s.typography.fontSize = 22; s.typography.lineSpacing = 1.6
        #expect(s.mdRenderConfig.fontSize == 22)
    }
    @Test func txtViewConfigReflectsSettings() {
        var s = makeStore(); s.typography.fontSize = 24; #expect(s.txtViewConfig.fontSize == 24)
    }
    @Test func cjkLetterSpacingWhenEnabled() { var s = makeStore(); s.typography.cjkSpacing = true; #expect(s.cjkLetterSpacing > 0) }
    @Test func cjkLetterSpacingWhenDisabled() { var s = makeStore(); s.typography.cjkSpacing = false; #expect(s.cjkLetterSpacing == 0) }
    #endif

    // MARK: - Bug #222: autoPageTurnInterval must not recurse

    /// Bug #222 / GH #882: a post-init assignment of an already in-range value
    /// to `autoPageTurnInterval`. Pre-fix the property was a stored property
    /// whose `didSet` re-assigned itself to clamp — under `@Observable` that
    /// re-enters the synthesized setter unboundedly → stack overflow. This
    /// test simply mutating the property post-init reproduces the crash
    /// (post-init because Swift suppresses observers during `init`). Post-fix
    /// the property is a `get`/`set` computed pair that clamps without
    /// observer re-entry, so the assignment completes.
    @Test func settingsStore_autoPageTurnInterval_inRangeAssignmentDoesNotRecurse() {
        var s = makeStore()
        s.autoPageTurnInterval = 10.0
        #expect(s.autoPageTurnInterval == 10.0)
        // A same-value re-assignment is the tightest recursion repro — pre-fix
        // `max(1,min(60,10)) == 10` still re-fired the setter forever.
        s.autoPageTurnInterval = 10.0
        #expect(s.autoPageTurnInterval == 10.0)
    }

    @Test func settingsStore_clampsAutoPageTurnInterval() {
        var s = makeStore()
        s.autoPageTurnInterval = 0.5
        #expect(s.autoPageTurnInterval == 1.0)
        s.autoPageTurnInterval = 999.0
        #expect(s.autoPageTurnInterval == 60.0)
    }

    @Test func settingsStore_persistsAutoPageTurnInterval() {
        let n = "RSS-apti-\(UUID().uuidString)"; let d = UserDefaults(suiteName: n)!
        var s1 = ReaderSettingsStore(defaults: d); s1.autoPageTurnInterval = 12.0
        #expect(ReaderSettingsStore(defaults: d).autoPageTurnInterval == 12.0)
        d.removePersistentDomain(forName: n)
    }
    @Test func persistenceRoundTrip() {
        let n = "RSS-p-\(UUID().uuidString)"; let d = UserDefaults(suiteName: n)!
        var s1 = ReaderSettingsStore(defaults: d); s1.typography.fontSize = 24
        let s2 = ReaderSettingsStore(defaults: d); #expect(s2.typography.fontSize == 24)
        d.removePersistentDomain(forName: n)
    }

    // MARK: - Bug #147: reconcileFromDefaults

    @Test func reconcileFromDefaults_isIdempotent() {
        // No external writes: reconcile should be a no-op (no value
        // changes, no persistence churn).
        let s = makeStore()
        let snapshotFontSize = s.typography.fontSize
        s.reconcileFromDefaults()
        #expect(s.typography.fontSize == snapshotFontSize)
    }

    @Test @MainActor func reconcileFromDefaults_resetsToDefaultTypographyWhenDefaultsHasNoEntry() {
        // Codex round-1 finding: the previous reconcile only assigned
        // typography when defaults had a decodable entry, leaving live
        // per-book typography in place when no global entry existed.
        // After the round-2 refactor, reconcile resets to TypographySettings()
        // (the init's fallback) when defaults has no `readerTypography`.
        let n = "RSS-rec-empty-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: n)!
        // Defaults has nothing — fresh suite.
        let s = ReaderSettingsStore(defaults: d)
        let defaultTypography = s.typography  // = TypographySettings()

        // Simulate per-book-active: set typography to a different size.
        let resolved = ResolvedSettings(
            fontSize: defaultTypography.fontSize + 8,
            fontName: defaultTypography.fontFamily.rawValue,
            lineSpacing: defaultTypography.lineSpacing,
            letterSpacing: 0,
            paragraphSpacing: defaultTypography.paragraphSpacing,
            pageMargin: defaultTypography.pageMargin,
            characterSpacing: defaultTypography.characterSpacing,
            firstLineIndentCharacters: defaultTypography.firstLineIndentCharacters
        )
        s.applyResolvedSettings(resolved)
        #expect(s.typography.fontSize == defaultTypography.fontSize + 8)

        // Reconcile while defaults still has no `readerTypography` entry.
        // Must reset to TypographySettings() — NOT keep the live value.
        s.reconcileFromDefaults()
        #expect(s.typography == defaultTypography,
                "reconcile must reset typography to default when defaults has no entry")
        d.removePersistentDomain(forName: n)
    }

    @Test @MainActor func reconcileFromDefaults_resetsFontSizeFromGlobalAfterPerBookDisable() {
        let n = "RSS-rec-font-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: n)!
        let s = ReaderSettingsStore(defaults: d)
        let globalSize = s.typography.fontSize

        // Per-book-active: applyResolvedSettings to a different size
        // (suppresses persistence — defaults stays at globalSize).
        let resolved = ResolvedSettings(
            fontSize: globalSize + 6, fontName: s.typography.fontFamily.rawValue,
            lineSpacing: s.typography.lineSpacing,
            letterSpacing: 0,
            paragraphSpacing: s.typography.paragraphSpacing,
            pageMargin: s.typography.pageMargin,
            characterSpacing: s.typography.characterSpacing,
            firstLineIndentCharacters: s.typography.firstLineIndentCharacters
        )
        s.applyResolvedSettings(resolved)
        #expect(s.typography.fontSize == globalSize + 6)

        // Per-book disable + reconcile: store back to global.
        s.reconcileFromDefaults()
        #expect(s.typography.fontSize == globalSize, "reconcile should reset font size to global")
        d.removePersistentDomain(forName: n)
    }

    // Bug #272: `allPersistedDefaultsKeys` is the single source the DebugBridge
    // `reset` uses to clear reader settings for deterministic verification.
    // Guard it against drift — every individual `*Key` constant must be present,
    // and the list must hold exactly those keys with no duplicates.
    @Test func allPersistedDefaultsKeysCoversEveryKey() {
        let expected: Set<String> = [
            ReaderSettingsStore.typographyKey,
            ReaderSettingsStore.epubLayoutKey,
            ReaderSettingsStore.autoPageTurnKey,
            ReaderSettingsStore.autoPageTurnIntervalKey,
            ReaderSettingsStore.pageTurnAnimationKey,
            ReaderSettingsStore.chineseConversionKey,
        ]
        let actual = ReaderSettingsStore.allPersistedDefaultsKeys
        #expect(Set(actual) == expected, "allPersistedDefaultsKeys drifted from the *Key constants")
        #expect(actual.count == expected.count, "allPersistedDefaultsKeys has duplicates")
    }
}
