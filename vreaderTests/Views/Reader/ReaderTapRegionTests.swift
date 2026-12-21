// Purpose: Unit coverage for the shared three-column tap surface
// (`readerTapRegion` + `postReaderTapRegion` in ReaderTapRegions.swift) —
// the single router every reader surface now calls into.
//
// Spec (静页阅读口径):
// - 单击（不分左右中）只开关底栏/设置卡片：posts `.readerContentDoubleTapped`.
// - 翻页只由左右滑动与长按选字承担。
//
// XCTest (not Swift Testing) on purpose: the sibling wiring test is an
// XCTestCase too, so both observer helpers (`nonisolated(unsafe)` flags and
// `expectation`) stay uniform across the two files.

import XCTest
import UIKit
@testable import vreader

@MainActor
final class ReaderTapRegionTests: XCTestCase {

    private let bounds = CGRect(x: 0, y: 0, width: 1000, height: 1000)

    // MARK: - Pure geometry

    func testRegion_leftThird_isToggleChrome() {
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 0, y: 500), in: bounds), .toggleChrome)
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 333, y: 500), in: bounds), .toggleChrome)
    }

    func testRegion_centreThird_isToggleChrome() {
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 334, y: 500), in: bounds), .toggleChrome)
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 500, y: 500), in: bounds), .toggleChrome)
    }

    func testRegion_rightThird_isToggleChrome() {
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 667, y: 500), in: bounds), .toggleChrome)
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 999, y: 500), in: bounds), .toggleChrome)
    }

    func testRegion_zeroSizeBounds_isNil() {
        XCTAssertNil(readerTapRegion(at: .zero, in: .zero))
        XCTAssertNil(readerTapRegion(at: CGPoint(x: 10, y: 10), in: CGRect(x: 0, y: 0, width: 0, height: 100)))
    }

    func testRegion_columnRunsFullHeight() {
        // No vertical dead band: a tap near the top and near the bottom of a
        // side column still resolves to that column.
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 50, y: 0), in: bounds), .toggleChrome)
        XCTAssertEqual(readerTapRegion(at: CGPoint(x: 950, y: 1000), in: bounds), .toggleChrome)
    }

    // MARK: - Dispatch, paged

    func testPost_pagedLeft_postsToggleChromeOnly() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 50, y: 500), in: bounds, isPaged: true)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    func testPost_pagedRight_postsToggleChromeOnly() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 950, y: 500), in: bounds, isPaged: true)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    func testPost_pagedCentre_postsToggleChromeOnly() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 500, y: 500), in: bounds, isPaged: true)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    // MARK: - Dispatch, scroll

    func testPost_scrollLeft_postsToggleChrome() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 50, y: 500), in: bounds, isPaged: false)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    func testPost_scrollRight_postsToggleChrome() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 950, y: 500), in: bounds, isPaged: false)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    func testPost_scrollCentre_postsToggleChrome() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 500, y: 500), in: bounds, isPaged: false)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerPreviousPage), 0)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    // MARK: - Dispatch, default flag

    func testPost_defaultIsPaged() {
        let spy = NotificationSpy(names: [.readerPreviousPage, .readerNextPage, .readerContentDoubleTapped])
        defer { spy.stop() }

        postReaderTapRegion(at: CGPoint(x: 950, y: 500), in: bounds)

        XCTAssertEqual(spy.count(.readerContentDoubleTapped), 1)
        XCTAssertEqual(spy.count(.readerNextPage), 0)
    }

    // MARK: - Fixture

    /// Counts every posted notification for a fixed name set. Observers are
    /// registered on `queue: .main` so delivery is synchronous for posts made
    /// on the main actor, keeping assertions race-free.
    private final class NotificationSpy {
        private let tokens: [NSObjectProtocol]
        private var counts: [Notification.Name: Int] = [:]

        init(names: [Notification.Name]) {
            tokens = names.map { name in
                NotificationCenter.default.addObserver(
                    forName: name, object: nil, queue: .main
                ) { [weak self] _ in
                    // All posts under test happen on the main actor.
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
}
