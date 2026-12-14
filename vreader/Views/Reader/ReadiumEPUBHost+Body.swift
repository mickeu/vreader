// Purpose: Feature #42 — body + open/teardown lifecycle for `ReadiumEPUBHost`,
// extracted from `ReadiumEPUBHost.swift` so the host stays under the ~300-line
// budget as it accreted WIs 5–12 + the WI-7/8/10b refinements. The `@State` and
// the `body` requirement stay on the struct (SwiftUI); this file owns the
// composed `coreBody`, the `.ready` navigator builder, and the `.task`/
// `.onDisappear` lifecycle helpers.
//
// @coordinates-with: ReadiumEPUBHost.swift, ReadiumNavigatorRepresentable.swift,
//   ReadiumEPUBHost+Background.swift (backgroundComposited),
//   ReadiumEPUBHost+Bilingual.swift (bilingualSurfaces),
//   ReadiumEPUBHost+Highlights.swift (highlightObservers, handleReadiumSelection),
//   ReadiumEPUBHost+TTSFollow.swift (ttsFollowObservers)

#if canImport(UIKit)
import SwiftUI
import UIKit
import ReadiumShared

extension ReadiumEPUBHost {

    /// True when the reader is in the scroll layout, in which the navigator is
    /// meant to run edge to edge under the glass.
    var scrollLayout: Bool {
        settingsStore.epubLayout != .paged
    }

    /// The band the paged navigator must page inside: the glass above it and
    /// the bottom bar below it. Three extra points under the glass — at that
    /// distance the first line reads as sitting under the bar rather than
    /// touching it.
    var viewportInsets: EdgeInsets {
        guard !scrollLayout else { return EdgeInsets() }
        // Absolute target, less what the page already sits below.
        //
        // Measured on a 1179×2556 screenshot: with this padding at 110 the first
        // line landed at 177.3pt, and the glass's lower edge at 107. The 110 was
        // added ON TOP of the 59pt top safe area (and ~8pt of Readium page
        // margin), so the padding has to make up only the difference from the
        // target — otherwise every value is over-applied by the safe area.
        let alreadyBelow = ReaderSafeAreaResolver.windowSafeAreaTop + Self.readiumPageMargin
        let padding = max(ReaderTextMetrics.firstLineTop - alreadyBelow, 0)
        return EdgeInsets(
            top: padding,
            leading: 0,
            // No bottom reservation: the bar is an overlay, and re-paginating
            // when it appears is what pushed the text up.
            bottom: 0,
            trailing: 0
        )
    }

    /// Readium's default publisher-margin factor (0.8 pt at 1.0) plus its own
    /// line box. Comes from the same screenshot as the target itself.
    private static let readiumPageMargin: CGFloat = 8

    /// Reading `@State` through its projected value inside a `ViewBuilder`
    /// yields the wrapper, not the commander, so unwrap it once here.
    var liveNavCommander: ReadiumNavCommander { navCommander }

    /// The theme the navigator is built with.
    var resolvedThemeForNavigator: ReaderThemeV2 {
        settingsStore.effectiveTheme(for: colorScheme)
    }

    /// The preference snapshot the log records whenever it changes.
    ///
    /// A theme tap changes `paperColorIndex` / `textColorStyle` / `textureStyle`
    /// but can leave `effectiveTheme` untouched (follow-system, or several
    /// paper colors inside one family) — so the signature carries those too.
    /// "Theme does not apply to EPUB" is two bugs that look alike: the
    /// preference never left the store, or the navigator never repainted.
    /// `settings: theme …` (panel) next to `readium prefs …` (here) tells them
    /// apart from one log dump. Written from the `onChange` only, never from a
    /// computed property read by `body`.
    var navigatorThemeSignature: String {
        let theme = settingsStore.effectiveTheme(for: colorScheme)
        return "theme=\(theme.rawValue) paper=\(settingsStore.paperColorIndex) "
            + "ink=\(settingsStore.textColorStyle) texture=\(settingsStore.textureStyle) "
            + "layout=\(settingsStore.epubLayout) size=\(settingsStore.typography.fontSize)"
    }

    @ViewBuilder
    var coreBody: some View {
        Group {
            switch viewModel?.state {
            case .ready(let publication):
                // WI-10b: wrap the navigator chain with the TTS-follow observers
                // (in `+TTSFollow`). The wrapped navigator auto-advances to track
                // the spoken position.
                ttsFollowObservers(readyNavigator(publication: publication),
                                   spineHrefs: publication.readingOrder.map(\.href))
            case .failed(let reason):
                // The reason never reaches the screen, so it goes to the log:
                // without it "unable to open" is indistinguishable from a
                // corrupt file, a missing file, or a RAM squeeze.
                let _ = DiagLog.write(
                    "readium open FAILED \(fingerprint.canonicalKey) exists=\(FileManager.default.fileExists(atPath: fileURL.path)) reason=\(reason)"
                )
                // Reuse the existing reader's failure messaging (rule 51 — no
                // new chrome): the same copy the dispatcher shows when a book
                // cannot be opened.
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text(L10n.text("reader.unable.to.open.this.book"))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("readiumOpenErrorView")
            case .loading, .none:
                ProgressView()
            }
        }
        .task { await openHostTask() }
        // WI-8: highlight observers (selection-popover present + create,
        // decoration clear, import re-restore) live in the `+Highlights`
        // extension's `highlightObservers` modifier (300-line budget).
        .modifier(highlightObservers)
        // Bug #303: select → Note parity — observe `.readerAnnotationRequested`
        // and present the designed `AddNoteSheet` (rule 51 reuse). Lives in the
        // `+Annotations` extension's `annotationObservers` modifier.
        .modifier(annotationObservers)
        // Bug #302: present the unified highlight-action popover (color / note /
        // copy / share / delete) when a stored highlight is TAPPED. The adapter's
        // `observeDecorationInteractions` posts `.readerHighlightTapped`; this
        // presenter (the same one legacy EPUB / TXT / MD attach) observes it and
        // opens the designed popover over `highlightCoordinator` (a
        // `HighlightMutating`). Inert until the coordinator is built / in previews
        // (the `IfAvailable` variant returns self when `mutating` is nil).
        .unifiedHighlightPopoverPresenterIfAvailable(
            modelContainer: modelContainer,
            bookFingerprintKey: fingerprint.canonicalKey,
            mutating: highlightCoordinator,
            theme: settingsStore.effectiveTheme(for: colorScheme),
            // Bug #316: supply the navigator's view as the popover host so a
            // tapped highlight (now carrying a non-zero point-derived anchor —
            // see `ReadiumDecorationHighlightAdapter.tapEvent`) opens as the
            // designed anchored CARD. Without a host view, `resolvedForm`
            // degrades even a non-zero rect back to the bottom sheet. The
            // decoration's `point`/`rect` are already in this view's space.
            hostViewProvider: { [weak highlightAdapter] in highlightAdapter?.hostView }
        )
        .onChange(of: navigatorThemeSignature) { _, signature in
            // Pairs with `settings: theme …` from the panel: whether a theme tap
            // reached the navigator at all is otherwise unanswerable from a log.
            DiagLog.write("readium prefs \(signature)")
        }
        .onDisappear { onHostDisappear() }
        // Bug #345 (Codex round-1 High): pause/resume the session with the
        // scene phase so backgrounded time never counts.
        .onChange(of: scenePhase) { _, newPhase in
            handleScenePhaseChange(newPhase)
        }
    }

    /// The Readium navigator view + its WI-9a nav observers for `.ready`. Extracted
    /// so `coreBody` stays compact and the WI-10b TTS-follow wrap reads as one line.
    @ViewBuilder
    func readyNavigator(publication: ReadiumShared.Publication) -> some View {
        // WI-7: read `theme` + `typography` + `epubLayout` directly here so
        // SwiftUI tracks all three as `@Observable` dependencies of this body — a
        // Display-settings change mutates one of them, re-runs the body, and
        // re-builds the representable with fresh preferences, which
        // `updateUIViewController` then re-submits.
        ReadiumNavigatorRepresentable(
            publication: publication,
            preferences: ReadiumEPUBReaderViewModel.epubPreferences(
                theme: resolvedThemeForNavigator,
                typography: settingsStore.typography,
                layout: settingsStore.epubLayout,
                // Gate-4 round-1: feed the per-format-calibrated `.epub` size (the
                // same calibration band the legacy EPUB engine renders through) so
                // perceived font size stays consistent across the two engines.
                calibratedFontSizePt: settingsStore.calibrator.calibratedSize(
                    forUnified: settingsStore.typography.fontSize, target: .epub
                ),
                // WI-7: clear the HTML body background so the composited
                // ThemeBackgroundView shows through (photo/custom-bg path).
                transparentBackground: shouldRenderTransparentBackground,
                // Bug #336 reopen: flush-justify only for CJK publications.
                isCJKContent: ReadiumEPUBReaderViewModel.isCJKLanguage(
                    publication.metadata.languages.first
                ),
                // Paper swatches / texture / brightness are the reader's own
                // controls; Readium only knows the five theme defaults.
                // Solid, not `readerBackgroundColor`: the textured paper is a
                // pattern colour, which Readium cannot encode and would drop
                // back to the theme default.
                paperColor: settingsStore.readerSolidBackgroundColor(for: colorScheme),
                // Ink is derived from the SOLID paper: `readerTextColor` walks
                // `getWhite`, which fails on the textured pattern colour and
                // would always pick the light-paper ink.
                inkColor: ReaderThemeAppearance.textColor(
                    ReaderTextColorStyle(rawValue: settingsStore.textColorStyle) ?? .automatic,
                    over: settingsStore.readerSolidBackgroundColor(for: colorScheme)
                )
            ),
            fingerprintKey: fingerprint.canonicalKey,
            readerToken: readerToken,
            initialLocation: restoredLocator,
            // Med-2: a representable can only return a placeholder controller
            // synchronously, so a navigator-init throw routes here to flip the host
            // to `.failed`. `[weak viewModel]` avoids mutating @State during render.
            onNavigatorInitFailure: { [weak viewModel] message in
                viewModel?.markNavigatorInitFailed(message)
            },
            // WI-6: forward `locationDidChange` into the VM's debounced save.
            // `@MainActor @Sendable` so the coordinator stays decoupled from the VM.
            onLocationChange: { [weak viewModel] locator in
                // Feature #85 WI-1: cross-engine restore one-shot — BEFORE any
                // save/record. The FIRST relocate fired at the book START
                // (the cross-engine fallback opened there). Convert the staged
                // position against THIS publication's reading order
                // (container-relative; the navigator is attached now, so
                // navCommander is valid) and navigate ONCE, then RETURN —
                // skipping the transient-start save (Gate-4 round-1 High: a
                // dismiss-before-navigate must NOT persist book-start over the
                // scroll position) + record + downstream. The navigate's own
                // relocate handles persistence at the real position. A failed
                // conversion clears the pending and falls through (best-effort
                // save of start), never stranding the open.
                if let pending = pendingCrossEngineRestore {
                    pendingCrossEngineRestore = nil
                    if let target = ReadiumEPUBReaderViewModel.readiumLocator(
                        fromVReader: pending,
                        spineHrefs: publication.readingOrder.map(\.href)
                    ) {
                        // Bug #352: remember the converted target so the
                        // post-inject re-assert can re-apply it (the inject
                        // shifts this position too).
                        crossEngineRestoreReadiumTarget = target
                        liveNavCommander.navigate(to: target)
                        return
                    }
                }
                viewModel?.save(readiumLocator: locator)  // WI-6 save
                // Gate-4 HIGH-1: remember the live locator so a first-enable toggle
                // (no location change of its own) resolves the VISIBLE chapter.
                // Compose — the WI-6 save above still runs.
                lastKnownReadiumLocator = locator
                // Feature #85 WI-1: record the freshest engine-neutral position
                // for the next host to read on a mode toggle / reopen.
                if let neutral = ReadiumEPUBReaderViewModel.makeVReaderLocator(
                    from: locator, fingerprintKey: fingerprint.canonicalKey,
                    fingerprint: fingerprint, originalFormat: fingerprint.format
                )?.legacyLocator {
                    ReaderPositionHandoff.shared.record(neutral, forKey: fingerprint.canonicalKey)
                }
                // WI-11b: drive the chapter-change enumerate off the same callback
                // (href change + enabled → enumerate; intra-chapter deduped). HIGH-2:
                // a persisted-on book enumerates on its FIRST locator.
                handleBilingualLocationChange(locator)
                // Bug #299: update the bottom-chrome scrubber + labels off the
                // same relocate.
                updateBottomChrome(from: locator)
                // Bug #313: the Readium host was the only format host that never
                // posted `.readerPositionDidChange`, so `currentLocator` stayed
                // nil → the TOC couldn't focus the current chapter. Post the
                // relocate's vreader locator — but only when its href resolves to
                // a known spine href (Codex Gate-4 MED), so an unresolved href
                // never overwrites a good `currentLocator` with a non-TOC-matchable
                // position.
                ReadiumPositionBroadcast.post(
                    ReadiumPositionBroadcast.spineResolved(
                        currentVReaderLocator(from: locator),
                        spineHrefs: bilingualSpineHrefs,
                        // Bug #318: the Readium reading-order hrefs, parallel to the
                        // parser's `bilingualSpineHrefs`, let a duplicate-basename
                        // relocate (whose href the normalizer left raw) map by index
                        // to its OPF spine href instead of being skipped.
                        readingOrderHrefs: publication.readingOrder.map(\.href)
                    )
                )
            },
            // WI-8 (new-highlight): cache the finalized selection + surface the
            // designed color-picker popover (handler in `+Highlights`).
            onSelection: { handleReadiumSelection($0) },
            // WI-8: the host-owned highlight adapter — bound to the live navigator
            // in the representable, detached on teardown.
            highlightAdapter: highlightAdapter,
            navCommander: navCommander,
            bilingualCommander: bilingualCommander,
            // WI-7: make the navigator view + spine WebViews transparent so the
            // ThemeBackgroundView composited behind shows through.
            transparentBackground: shouldRenderTransparentBackground,
            // Feature #54 Phase D-1: the enabled content-replacement rules for
            // this book — applied CFI-safely to each spine's text nodes.
            replacementRules: replacementRules,
            // Bug #340: themed selection wash + accent handles (parity with the
            // legacy engine's ::selection rule and #324's UITextView tint).
            selectionAccentCSS: settingsStore.effectiveTheme(for: colorScheme).selectionCSSColors.accent,
            selectionTextCSS: settingsStore.effectiveTheme(for: colorScheme).selectionCSSColors.text,
            selectionTintColor: settingsStore.effectiveTheme(for: colorScheme).accentColor,
            pageTurnAnimation: settingsStore.pageTurnAnimation,
            paperBackground: settingsStore.readerSolidBackgroundColor(for: colorScheme)
        )
        .ignoresSafeArea(edges: .bottom)
        // Paged layout only: the navigator is laid out edge to edge, so it pages
        // against the FULL screen height while the top glass and the bottom bar
        // sit on top of it. Every page then ends under the chrome and the next
        // one opens mid-sentence — the "first line does not continue" break. The
        // padding gives the paginator the box the reader can actually see.
        // Scroll layout keeps the edge-to-edge look, so it gets nothing here.
        // A real layout inset, and the TOP safe area is kept (only the bottom
        // is ignored for the home indicator). With the top ignored as well,
        // every point added here was cancelled by the navigator re-claiming its
        // own inset — which is why the first line never moved no matter what
        // the value was.
        .padding(.top, viewportInsets.top)
        .onAppear {
            DiagLog.write(
                "readium paged topPad=\(viewportInsets.top) safeTop=\(ReaderSafeAreaResolver.windowSafeAreaTop) target=\(ReaderTextMetrics.firstLineTop)"
            )
        }
        .padding(.bottom, viewportInsets.bottom)
        // WI-9a: the jump observer resolves a (legacy, OPF-relative) vreader
        // `Locator` href against the publication's reading-order.
        // Page turns run through the shared animator like every other format,
        // so "平移 / 仿真" makes the same picture here. Without this the Readium
        // navigator moved on its own and neither setting had any effect.
        .onReceive(NotificationCenter.default.publisher(for: .readerNextPage)) { _ in
            guard let target = liveNavCommander.navigatorView else { return }
            PageTurnAnimator.perform(
                container: target,
                animation: settingsStore.pageTurnAnimation,
                direction: .forward,
                waitForRender: { done in PageTurnAnimator.waitForFrames(2, then: done) }
            ) {
                liveNavCommander.nextPage()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerPreviousPage)) { _ in
            guard let target = liveNavCommander.navigatorView else { return }
            PageTurnAnimator.perform(
                container: target,
                animation: settingsStore.pageTurnAnimation,
                direction: .backward,
                waitForRender: { done in PageTurnAnimator.waitForFrames(2, then: done) }
            ) {
                liveNavCommander.previousPage()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .readerNavigateToLocator)) { notification in
            guard let vLocator = notification.object as? Locator,
                  let readiumLocator = ReadiumEPUBReaderViewModel.readiumLocator(
                    fromVReader: vLocator,
                    spineHrefs: publication.readingOrder.map(\.href)
                  ) else { return }
            liveNavCommander.navigate(to: readiumLocator)
        }
    }

    /// Host open lifecycle (`.task`): VM + highlight coordinator, restore saved
    /// position before mount, open bilingual parser + VM + publication, restore.
    func openHostTask() async {
        guard viewModel == nil else { return }
        // Reopening this book in the session reuses the loaded model, so the
        // reader shows content immediately instead of re-parsing the EPUB.
        let cacheKey = fingerprint.canonicalKey
        BookOpenCache.shared.setActiveBook(cacheKey)
        if let cached = BookOpenCache.shared.value(
            for: cacheKey, as: ReadiumEPUBReaderViewModel.self
        ) {
            // The model (and its publication) is reused, but everything this
            // host owns still has to be rebuilt for the new mount: the
            // highlight coordinator and this mount's replacement rules.
            let persistence = PersistenceActor(modelContainer: modelContainer)
            // The navigator is rebuilt on every mount and always opens at the
            // spine start; without the saved position it drags the stored one
            // back to page one. A cached model keeps its publication, not its
            // place, so feed it the same locator a cold open resolves.
            if let envelope = await cached.restoredReadiumLocator() {
                restoredLocator = envelope
            } else if let handoff = ReaderPositionHandoff.shared
                .latestLocator(forKey: cacheKey) {
                pendingCrossEngineRestore = handoff
            } else {
                pendingCrossEngineRestore = try? await persistence.loadPosition(
                    bookFingerprintKey: cacheKey)
            }
            if restoredLocator != nil || pendingCrossEngineRestore != nil {
                bilingualRestoreReassertGate.arm()
            }
            replacementRules = await MDReplacementRuleFetcher.rules(
                container: modelContainer, bookKey: cacheKey
            )
            // An await above can hand the earlier view model back: a cached
            // model that was closed (dropped from the cache) cannot reopen.
            guard viewModel == nil else { return }
            highlightCoordinator = HighlightCoordinator(
                renderer: highlightAdapter,
                persistence: persistence,
                bookFingerprintKey: cacheKey
            )
            // The cached model ended its session when the reader left, so
            // returning to the book starts a new one — otherwise the time
            // read after this point would not be recorded.
            cached.resumeSessionAfterReturning()
            viewModel = cached
            return
        }
        let persistence = PersistenceActor(modelContainer: modelContainer)
        // Feature #54 Phase D-1: fetch the book's enabled content-replacement
        // rules (global + book-scoped) before the navigator mounts, so the
        // representable seeds them onto the coordinator for the first spine.
        // Same fetcher the native MD path uses (format-neutral despite the name).
        replacementRules = await MDReplacementRuleFetcher.rules(
            container: modelContainer, bookKey: fingerprint.canonicalKey
        )
        // Bug #345: session lifecycle for the DEFAULT engine — reading-
        // session rows (stats dashboard) + the ticking session-time label the
        // bottom chrome shows (parity with TXT/MD/PDF/legacy-EPUB). Position
        // persistence stays on the VM's own debounced path; the helper's
        // position service is constructed for API completeness but never
        // handed a locator.
        let sessionLifecycle = ReaderLifecycleHelper(
            bookFingerprint: fingerprint,
            positionService: ReaderPositionService(
                bookFingerprintKey: fingerprint.canonicalKey,
                deviceId: ReaderContainerView.deviceId,
                persistence: persistence
            ),
            sessionTracker: ReadingSessionTracker(
                clock: SystemClock(),
                store: SwiftDataSessionStore(modelContainer: modelContainer),
                deviceId: ReaderContainerView.deviceId
            ),
            positionStore: persistence,
            statsStore: persistence
        )
        let vm = ReadiumEPUBReaderViewModel(
            fileURL: fileURL,
            fingerprint: fingerprint,
            persistence: persistence,
            deviceId: ReaderContainerView.deviceId,
            sessionLifecycle: sessionLifecycle
        )
        viewModel = vm
        BookOpenCache.shared.store(vm, for: cacheKey)
        // WI-8: build the highlight coordinator over the host-owned adapter so
        // restore-on-open + the `.readerHighlightRemoved` observer route through
        // the shared highlight lifecycle (mirrors the legacy EPUB container). The
        // adapter binds to the navigator separately (in the representable) once
        // `state == .ready`.
        highlightCoordinator = HighlightCoordinator(
            renderer: highlightAdapter,
            persistence: persistence,
            bookFingerprintKey: fingerprint.canonicalKey
        )
        // WI-6: load the saved position BEFORE the navigator mounts (the
        // representable is only built once `state == .ready`) so the navigator
        // opens directly at the restored locator instead of the start. nil →
        // open at the start (first-open / nothing saved).
        // Feature #85 WI-1: same-engine restore (the `.readium` envelope) opens
        // directly at the position via `initialLocation`. If the envelope is
        // absent (a scroll-mode legacy #71 session CLEARS it + writes a standard
        // legacy `Locator`), stage a CROSS-ENGINE restore — the freshest
        // in-session handoff position, else the disk legacy locator — applied
        // ONCE post-open in the navigator's first `onLocationChange`, because
        // converting its href needs the publication's reading order (only
        // available after `vm.open()`). Avoids the scroll→paged book-top restart
        // (Gate-2 Critical) without the pre-mount race (Gate-4 round-1 High).
        if let envelope = await vm.restoredReadiumLocator() {
            restoredLocator = envelope
        } else if let handoff = ReaderPositionHandoff.shared
            .latestLocator(forKey: fingerprint.canonicalKey) {
            pendingCrossEngineRestore = handoff
        } else {
            pendingCrossEngineRestore = try? await persistence.loadPosition(
                bookFingerprintKey: fingerprint.canonicalKey)
        }
        // Bug #352: arm the post-inject position re-assert whenever a restore
        // target exists. Only the bilingual inject path consumes it, so this
        // is a no-op when bilingual is off; when on, it corrects the backward
        // drift the inject otherwise causes (inject grows content under the
        // just-restored page → the held page shows earlier content).
        if restoredLocator != nil || pendingCrossEngineRestore != nil {
            bilingualRestoreReassertGate.arm()
        }
        // WI-11b Gate-4 round-3 HIGH-1 (persisted-on open race): build the
        // bilingual parser + VM BEFORE `vm.open()` flips `state = .ready` and
        // mounts the navigator, so the navigator's initial `locationDidChange`
        // sees a non-nil VM and a persisted-on book's only initial enumerate
        // isn't dropped. Neither call depends on the Readium publication.
        await openBilingualParser()
        ensureBilingualViewModel()
        await vm.open()
        // Codex round-2 Medium: if the open completed while the app was
        // already backgrounded (user opened a book and immediately switched
        // away), pause the just-begun session so background time never
        // counts; the `.active` transition resumes it.
        if scenePhase != .active {
            await vm.onBackground()
        }
        // WI-8: restore stored highlights once the publication is open. The
        // adapter tracks the set even before the navigator attaches, so the
        // decorations submit as soon as `attach(navigator:)` runs in the
        // representable's `makeUIViewController`. `forHref: nil` — Readium
        // decorations are book-wide; the navigator renders only those whose
        // locators fall on visible spine items.
        await highlightCoordinator?.restoreAll()
    }

    /// Host teardown (`.onDisappear`). High (bug #252 lesson): the host owns the
    /// VM (+ its `Publication`) via @State, so close fires only on a genuine nav
    /// pop — releasing file handles deterministically. Registry + navigator
    /// teardown live in `dismantleUIViewController`. `closeAndFlush()` awaits the
    /// final position save in a background task so it survives the dismiss.
    /// Bug #345 (Codex round-1 High): pause/resume the reading session with
    /// the scene phase so backgrounded time never counts (mirrors the legacy
    /// EPUB container's handler, incl. the background-task guard around the
    /// final flush).
    func handleScenePhaseChange(_ newPhase: ScenePhase) {
        guard let viewModel else { return }
        switch newPhase {
        case .background, .inactive:
            let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
            Task {
                await viewModel.onBackground()
                if bgTaskID != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskID)
                }
            }
        case .active:
            viewModel.onForeground()
        @unknown default:
            break
        }
    }

    func onHostDisappear() {
        // Bug #352: drop any pending restore re-assert on teardown — disarm
        // AND cancel the delayed navigate so it can't fire against a
        // re-mounted host (Codex round-1/3 Medium).
        cancelBilingualRestoreReassert()
        // The first location of the next mount arrives late; until it does the
        // host needs this mount's last page, or the navigator's start position
        // is what gets recorded and the stored place walks back to page one.
        if let live = lastKnownReadiumLocator,
           let neutral = ReadiumEPUBReaderViewModel.makeVReaderLocator(
               from: live,
               fingerprintKey: fingerprint.canonicalKey,
               fingerprint: fingerprint,
               originalFormat: fingerprint.format
           )?.legacyLocator {
            ReaderPositionHandoff.shared.record(neutral, forKey: fingerprint.canonicalKey)
        }
        BookOpenCache.shared.clearActiveBook(ifMatching: fingerprint.canonicalKey)
        BookOpenCache.shared.releaseDeferred(for: fingerprint.canonicalKey)
        guard let viewModel else { return }
        let stillCached = BookOpenCache.shared.contains(fingerprint.canonicalKey)
        let bgTaskID = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        Task {
            // A cached book stays open so a re-entry renders immediately; it
            // still records the position and ends the session row on leave.
            if stillCached {
                await viewModel.flushAndEndSession()
            } else {
                await viewModel.closeAndFlush()
            }
            if bgTaskID != .invalid {
                UIApplication.shared.endBackgroundTask(bgTaskID)
            }
        }
    }
}
#endif
