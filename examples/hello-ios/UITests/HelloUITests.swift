import XCTest

final class HelloUITests: XCTestCase {
    func testHelloWorldVisible() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let greeting = app.staticTexts["hello-world"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 10))
        XCTAssertEqual(greeting.label, "Hello World")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
