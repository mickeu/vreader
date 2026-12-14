// Purpose: the system page-curl's data-source decision, pinned as a pure
// function.
//
// The crash this guards (2026-12-14, build 129, five aborts in ten minutes):
// `UIPageViewController` raised `missing content controller`, because the data
// source answered neighbours by comparing controller IDENTITY
// (`viewController === oldPage`). UIKit does not promise to hand back the exact
// instance it was given — its queuing scroll view re-wraps children — so the
// comparison failed, the answer was `nil`, and UIKit aborted (uncatchable).
//
// The contract now: the passed-in controller is ignored. The direction alone
// decides which side of the sheet this turn asks about, and that side always
// gets its page. The other side answers `nil` on purpose — a turn has exactly
// two faces, and a page that answered on both sides would be its own neighbour.
//
// @coordinates-with: SystemPageCurl.swift — `answeredSide(forward:)`

import Testing
@testable import vreader

// `SystemPageCurlPresenter` is main-actor isolated as a type, so reaching its
// static decision needs the same isolation here.
@MainActor
@Suite("System page curl — neighbour decision")
struct SystemPageCurlNeighbourTests {

    @Test("A forward turn asks about the trailing side")
    func forwardAsksTrailing() {
        #expect(SystemPageCurlPresenter.answeredSide(forward: true) == .trailing)
    }

    @Test("A reverse turn asks about the leading side")
    func reverseAsksLeading() {
        #expect(SystemPageCurlPresenter.answeredSide(forward: false) == .leading)
    }

    @Test("The two directions must not answer the same side")
    func sidesDifferByDirection() {
        // Same side for both directions would put the mounted page on both
        // sides of itself — the self-neighbour shape.
        #expect(
            SystemPageCurlPresenter.answeredSide(forward: true)
                != SystemPageCurlPresenter.answeredSide(forward: false)
        )
    }

    @Test("Every direction answers a side — the answer type is not optional")
    func everyDirectionAnswers() {
        for forward in [true, false] {
            let side = SystemPageCurlPresenter.answeredSide(forward: forward)
            #expect(side == .leading || side == .trailing,
                    "forward=\(forward) produced no side; the asked side must always resolve")
        }
    }
}
