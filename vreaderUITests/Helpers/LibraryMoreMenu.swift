// Purpose: Opens the Library's overflow toolbar menu.
//
// Liquid Glass re-shell: Collections, OPDS Catalogs, AI Chat and Search
// live inside the system toolbar's `Menu` (`libraryMoreMenuButton`) so the
// bar stays at four items. A `Menu` item does not exist in the
// accessibility tree until the menu is open, so every test that taps one
// must open the menu first — this is the one place that knows how.

import XCTest

enum LibraryMoreMenu {
    /// Opens the Library overflow menu, leaving its items hittable.
    /// Fails the test (with a clear message) when the button never appears.
    @MainActor
    static func open(_ app: XCUIApplication,
                     timeout: TimeInterval = 5) {
        let more = app.buttons[AccessibilityID.libraryMoreMenuButton]
        XCTAssertTrue(
            more.waitForHittable(timeout: timeout),
            "Library overflow menu button should be hittable"
        )
        more.tap()
    }

    /// Opens the overflow menu, then returns the menu item with `identifier`
    /// already resolved and asserted to exist.
    @MainActor
    static func item(_ identifier: String,
                     in app: XCUIApplication,
                     timeout: TimeInterval = 5) -> XCUIElement {
        open(app, timeout: timeout)
        let element = app.buttons[identifier]
        XCTAssertTrue(
            element.waitForExistence(timeout: timeout),
            "Menu item \(identifier) should exist after opening the Library overflow menu"
        )
        return element
    }
}
