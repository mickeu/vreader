// Purpose: Tests for PageTurnAnimator — page turn animation types and logic.
// Validates animation enum codability, reduce-motion respect, and direction semantics.
//
// @coordinates-with PageTurnAnimator.swift

import Testing
import Foundation
@testable import vreader

@Suite("PageTurnAnimator")
struct PageTurnAnimatorTests {

    // MARK: - PageTurnAnimation Codable

    @Test func animation_codable_roundTrip_slide() throws {
        let original = PageTurnAnimation.slide
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PageTurnAnimation.self, from: data)
        #expect(decoded == original)
    }

    @Test func animation_rawValue_slide() {
        #expect(PageTurnAnimation.slide.rawValue == "slide")
    }

    // MARK: - Direction

    @Test func direction_forward_backward_distinct() {
        let forward = PageTurnAnimator.Direction.forward
        let backward = PageTurnAnimator.Direction.backward
        #expect(forward != backward)
    }

    // MARK: - Animation Duration

    @Test func animation_slide_duration_300ms() {
        #expect(PageTurnAnimator.duration(for: .slide) == 0.3)
    }

    @Test func animation_respectsReduceMotion_returnsZero() {
        // When reduceMotion is simulated, all durations should be 0
        #expect(PageTurnAnimator.duration(for: .slide, reduceMotion: true) == 0)
        #expect(PageTurnAnimator.duration(for: .curl, reduceMotion: true) == 0)
    }

    @Test func animation_respectsReduceMotion_nonReduced_normalDuration() {
        #expect(PageTurnAnimator.duration(for: .slide, reduceMotion: false) == 0.3)
        #expect(PageTurnAnimator.duration(for: .curl, reduceMotion: false) == 0.4)
    }

    // MARK: - All Cases

    @Test func animation_allCases() {
        let cases = PageTurnAnimation.allCases
        #expect(cases.count == 2)
        #expect(cases.contains(.slide))
        #expect(cases.contains(.curl))
    }

    // MARK: - Sendable

    @Test func animation_isSendable() {
        let animation: Sendable = PageTurnAnimation.slide
        #expect(animation is PageTurnAnimation)
    }
}
