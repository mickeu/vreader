// Purpose: Bridge-level tests for the three-column tap surface on the TXT
// path. `ReaderTapRegionTests` covers the routing function itself; this file
// proves the bridges actually call it with the right coordinates and the right
// `isPaged` gate, so the `.readerNextPage` / `.readerPreviousPage` consumers
// and the chrome toggle wake up as specified.
//
// Spec (locked by the user):
// - Paged: left third → `.readerPreviousPage`, right third → `.readerNextPage`,
//   centre third → `.readerContentDoubleTapped` (historical name, single-tap
//   driven, toggles the chrome).
// - Scroll: side thirds are inert — zero notifications; centre toggles chrome.
//
// We exercise `TXTTextViewBridge.Coordinator.handleContentTap` directly with a
// real UITextView fixture — the UIKit gesture system is hard to simulate from
// XCTest, so we synthesize a `UITapGestureRecognizer` and fold a stub
// `location(in:)` through subclassing. The chunked TXT coordinator follows the
// same shape (`TXTChunkedReaderBridge.Coordinator.handleContentTap`); the PDF /
// EPUB / Foliate paths feed the same router function directly.
//
// @coordinates-with: ReaderTapRegions.swift, TXTTextViewBridgeCoordinator.swift,
//                    TXTChunkedReaderBridge.swift, ReaderNotifications.swift

import XCTest
import UIKit
@testable import vreader

/// Subclass of UITapGestureRecognizer that lets the test set a deterministic
/// `location(in:)` return value — the production UIKit machinery doesn't fire
/// our recognizer in an XCTest context, so we stub the geometry.
@MainActor
private final class FakeTapRecognizer: UITapGestureRecognizer {
    var stubLocation: CGPoint = .zero
    var stubView: UIView?

    override func location(in view: UIView?) -> CGPoint {
        return stubLocation
    }

    override var view: UIView? {
        return stubView
    }
}

/// Counts posts for a fixed set of notification names. Observers use
/// `queue: .main`, which delivers synchronously for posts made on the main
/// actor — so `XCTAssertEqual` right after the call is race-free.
@MainActor
private final class NotificationSpy {
    private let tokens: [NSObjectProtocol]
    private var counts: [Notification.Name: Int] = [:]

    init(names: [Notification.Name]) {
        tokens = names.map { name in
            NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.counts[name, default: 0] += 1
                }
            }
        }
    }

    func stop() {
        tokens.forEach(NotificationCenter.default.removeObserver)
    }

    func count(_ name: Notification.Name) -> Int {
        counts[name, default: 0]
    }

    var total: Int {
        counts.values.reduce(0, +)
    }
}

@MainActor
final class ReaderBridgeSideTapWiringTests: XCTestCase {

    private static let watched: [Notification.Name] = [
        .readerPreviousPage, .readerNextPage, .readerContentDoubleTapped,
    ]

    /// Builds a coordinator with a 1000×1000 text view and a tap fixture at
    /// `x` on the vertical centre line.
    private func makeTapCoordinator(
        layout: EPUBLayoutPreference?,
        x: CGFloat
    ) -> (TXTTextViewBridge.Coordinator, FakeTapRecognizer) {
        let coordinator = TXTTextViewBridge.Coordinator(delegate: nil)
        coordinator.pagedLayout = layout

        let textView = UITextView(frame: CGRect(x: 0, y: 0, width: 1000, height: 1000))
        coordinator.activeTextView = textView

        let gesture = FakeTapRecognizer()
        gesture.stubView = textView
        gesture.stubLocation = CGPoint(x: x, y: 500)
        return (coordinator, gesture)
    }

    // MARK: - TXT non-chunked path (TXTTextViewBridge.Coordinator), paged

    func test_txtBridge_pagedLeftZoneTap_postsPreviousPageOnly() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .paged, x: 50)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.count(.readerPreviousPage), 1)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 0)
    }

    func test_txtBridge_pagedRightZoneTap_postsNextPageOnly() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .paged, x: 900)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.count(.readerNextPage), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 0)
    }

    func test_txtBridge_pagedCenterTap_postsChromeToggle() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .paged, x: 500)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1,
                       "centre tap must toggle the chrome via .readerContentDoubleTapped")
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    // MARK: - TXT non-chunked path, scroll

    func test_txtBridge_scrollLeftZoneTap_postsNothing() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .scroll, x: 50)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.total, 0,
                       "scroll-mode side tap must be inert: no page turn, no chrome toggle")
    }

    func test_txtBridge_scrollRightZoneTap_postsNothing() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .scroll, x: 900)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.total, 0,
                       "scroll-mode side tap must be inert: no page turn, no chrome toggle")
    }

    func test_txtBridge_scrollCenterTap_postsChromeToggle() {
        let (coordinator, gesture) = makeTapCoordinator(layout: .scroll, x: 500)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.total, 1)
    }

    // MARK: - Default (unwired) layout

    func test_txtBridge_nilLayout_sideTapPublishesNoPageTurn() {
        let (coordinator, gesture) = makeTapCoordinator(layout: nil, x: 900)
        let spy = NotificationSpy(names: Self.watched)
        defer { spy.stop() }

        coordinator.handleContentTap(gesture)

        XCTAssertEqual(spy.count(.readerNextPage), 0,
                       "nil layout is scroll-equivalent: a right-side tap must not page forward")
        XCTAssertEqual(spy.total, 0)
    }
}
