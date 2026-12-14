// Purpose: Pin the EPUB host identity the dispatcher keys its subtree on.
//
// The layout preference picks the ENGINE (Readium when paged, the legacy
// WebView when scrolling, feature #85), so switching it must replace the host
// rather than restyle the current one. Both hosts own a UIKit surface and
// async `@State` that SwiftUI cannot infer from two `if` branches — the
// explicit `.id(...)` is what makes the switch a real teardown, and this file
// is what keeps that identity honest.
//
// @coordinates-with: ReaderContainerView.swift — `epubHostIdentity(_:)`

import Testing
@testable import vreader

@Suite("EPUB host identity")
struct EPUBHostIdentityTests {

    @Test func routeChangeChangesIdentity() {
        let paged = ReaderContainerView.epubHostIdentity(
            fingerprintKey: "abc", route: .epubReadium
        )
        let scroll = ReaderContainerView.epubHostIdentity(
            fingerprintKey: "abc", route: .epubWKWebView
        )
        #expect(paged != scroll, "a layout switch must hand SwiftUI a new identity")
    }

    @Test func sameRouteSameIdentity() {
        // Typography, theme and animation changes must NOT remount the host —
        // they are not part of the key.
        #expect(
            ReaderContainerView.epubHostIdentity(fingerprintKey: "abc", route: .epubReadium)
                == ReaderContainerView.epubHostIdentity(fingerprintKey: "abc", route: .epubReadium)
        )
    }

    @Test func differentBooksDifferentIdentity() {
        #expect(
            ReaderContainerView.epubHostIdentity(fingerprintKey: "abc", route: .epubReadium)
                != ReaderContainerView.epubHostIdentity(fingerprintKey: "xyz", route: .epubReadium)
        )
    }
}
