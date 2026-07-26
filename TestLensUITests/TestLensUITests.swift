import XCTest

final class TestLensUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSampleReportCanBeExplored() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.buttons["chooseResultButton"].waitForExistence(timeout: 3))
        app.buttons["sampleReportButton"].click()

        XCTAssertTrue(app.buttons["runSummaryButton"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Storefront Release Candidate"].exists)
        XCTAssertTrue(app.buttons["exportReportButton"].exists)
        XCTAssertTrue(app.buttons["expandAllSuitesButton"].exists)
        XCTAssertTrue(app.buttons["collapseAllSuitesButton"].exists)
        app.buttons["expandAllSuitesButton"].click()

        let failedTest = app.staticTexts["testGuestCheckoutWithApplePay()"].firstMatch
        XCTAssertTrue(failedTest.waitForExistence(timeout: 3))
        failedTest.click()

        XCTAssertTrue(app.staticTexts["Failure hierarchy"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["FAILED HERE"].exists)

        app.buttons["closeResultButton"].click()
        XCTAssertTrue(app.buttons["chooseResultButton"].waitForExistence(timeout: 3))
    }
}
