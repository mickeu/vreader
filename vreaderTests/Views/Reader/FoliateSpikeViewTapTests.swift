// Purpose: AZW3/Foliate centre-tap routing. FoliateSpikeView's Coordinator
// handles the `tap` message the JS bundle posts on a content click.
//
// Spec (locked by the user):
// - A tap carrying geometry routes through `postReaderTapRegion`, so a paged
//   side tap turns the page and the centre third toggles the chrome.
// - A tap with NO usable geometry (a bare `tap`, or a payload missing
//   `x/y/w/h`) can only mean "centre": it posts the chrome toggle and never
//   guesses a turn.

#if canImport(UIKit)
import Testing
import Foundation
import UIKit
@testable import vreader

@MainActor
@Suite("Foliate content tap — three-column routing")
struct FoliateSpikeViewTapTests {

    /// Counts posts for one notification name. `queue: nil` delivers
    /// synchronously on the posting thread, and `handleMessage` runs on the
    /// main actor, so no runloop drain (and no flake under load) is needed.
    @MainActor
    private final class NotificationCapture {
        private(set) var count = 0
        private let token: NSObjectProtocol

        init(_ name: Notification.Name) {
            var observer: NSObjectProtocol?
            observer = NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: nil
            ) { _ in
                MainActor.assumeIsolated { self.count += 1 }
            }
            token = observer!
        }

        func stop() {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func makeCoordinator(flow: String) -> FoliateSpikeView.Coordinator {
        FoliateSpikeView.Coordinator(
            initialLayoutFlow: flow,
            onBookReady: { _ in },
            onError: { _ in }
        )
    }

    @Test func tapWithoutGeometry_postsChromeToggle() async {
        let coordinator = makeCoordinator(flow: "paginated")
        let chrome = NotificationCapture(.readerContentDoubleTapped)
        let next = NotificationCapture(.readerNextPage)
        let previous = NotificationCapture(.readerPreviousPage)
        defer {
            chrome.stop()
            next.stop()
            previous.stop()
        }

        await coordinator.handleMessage(name: "tap", body: NSNull())

        #expect(chrome.count == 1,
                "a bare tap has no position — it can only toggle the chrome")
        #expect(next.count == 0)
        #expect(previous.count == 0)
    }

    @Test func tapWithEmptyPayload_postsChromeToggle() async {
        let coordinator = makeCoordinator(flow: "paginated")
        let chrome = NotificationCapture(.readerContentDoubleTapped)
        let next = NotificationCapture(.readerNextPage)
        defer {
            chrome.stop()
            next.stop()
        }

        await coordinator.handleMessage(name: "tap", body: [String: Any]())

        #expect(chrome.count == 1)
        #expect(next.count == 0)
    }

    @Test func pagedSideTap_turnsThePage() async {
        let coordinator = makeCoordinator(flow: "paginated")
        let chrome = NotificationCapture(.readerContentDoubleTapped)
        let next = NotificationCapture(.readerNextPage)
        defer {
            chrome.stop()
            next.stop()
        }

        await coordinator.handleMessage(
            name: "tap", body: ["x": 950.0, "y": 500.0, "w": 1000.0, "h": 1000.0] as [String: Any]
        )

        #expect(next.count == 1)
        #expect(chrome.count == 0)
    }

    @Test func pagedCentreTap_togglesChrome() async {
        let coordinator = makeCoordinator(flow: "paginated")
        let chrome = NotificationCapture(.readerContentDoubleTapped)
        let next = NotificationCapture(.readerNextPage)
        defer {
            chrome.stop()
            next.stop()
        }

        await coordinator.handleMessage(
            name: "tap", body: ["x": 500.0, "y": 500.0, "w": 1000.0, "h": 1000.0] as [String: Any]
        )

        #expect(chrome.count == 1)
        #expect(next.count == 0)
    }

    @Test func scrollSideTap_isInert() async {
        let coordinator = makeCoordinator(flow: "scroll")
        let chrome = NotificationCapture(.readerContentDoubleTapped)
        let next = NotificationCapture(.readerNextPage)
        let previous = NotificationCapture(.readerPreviousPage)
        defer {
            chrome.stop()
            next.stop()
            previous.stop()
        }

        await coordinator.handleMessage(
            name: "tap", body: ["x": 950.0, "y": 500.0, "w": 1000.0, "h": 1000.0] as [String: Any]
        )

        #expect(next.count == 0, "scroll mode has no turn columns")
        #expect(previous.count == 0)
        #expect(chrome.count == 0)
    }
}
#endif
