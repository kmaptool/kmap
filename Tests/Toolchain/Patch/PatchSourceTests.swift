import XCTest

@testable import kmap

final class PatchSourceTests: XCTestCase {
    private func source(_ text: String) throws -> URL {
        let src = try scratchFolder()
        try FileTools.write(text, to: src.appendingPathComponent("A.java"))
        return src
    }

    /// The 2nd edit is anchored in the text of the 1st.
    func testTheEditsOfAFileAreAppliedInOrderAndToTheFirstPlace() throws {
        let src = try source("one two one")
        try PatchSource.apply(
            [PatchEdit("A.java", "one", "1 three"), PatchEdit("A.java", "three", "3")],
            under: src,
            revision: "1"
        )
        XCTAssertEqual(try String(contentsOf: src.appendingPathComponent("A.java"), encoding: .utf8), "1 3 two one")
    }

    func testAnotherReleaseIsRefused() throws {
        let src = try source("one")
        for (edit, words) in [
            (PatchEdit("A.java", "two", ""), "r7 has changed A.java"), (PatchEdit("B.java", "one", ""), "B.java")
        ] {
            XCTAssertThrowsError(try PatchSource.apply([edit], under: src, revision: "7")) {
                XCTAssertTrue($0.localizedDescription.contains(words), $0.localizedDescription)
            }
        }
    }
}
