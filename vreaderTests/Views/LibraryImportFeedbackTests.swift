#if canImport(XCTest)
import XCTest
@testable import vreader

@MainActor
final class LibraryImportFeedbackTests: XCTestCase {
    func testDismissPresentsImportsArrivingWhileAlertIsVisible() async {
        let feedback = LibraryImportFeedback()
        feedback.enqueue(title: "First")
        try? await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(feedback.message, String.localizedStringWithFormat(
            String(localized: "library.import.added"), "First"
        ))

        feedback.enqueue(title: "Second")
        feedback.dismiss()

        XCTAssertEqual(feedback.message, String.localizedStringWithFormat(
            String(localized: "library.import.added"), "Second"
        ))
    }
}
#endif
