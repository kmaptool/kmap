import XCTest

@testable import kmap

final class FilePickerTests: XCTestCase {
    func testTheDialogNeverOpensFromATest() {
        // The dialog waits until it is closed, so a test run opens none.
        XCTAssertNil(FilePicker.choose(.directory, prompt: "this must not appear"))
        XCTAssertNil(FilePicker.choose(.file(extensions: ["typ"]), prompt: "nor this"))
    }
}
