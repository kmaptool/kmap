import XCTest

@testable import kmap

final class XpmAlphaTests: XCTestCase {
    /// `alpha=` as in mkgmap: any word that ends in `alpha`, in any case. The last one counts, and
    /// the number ends at its last digit. On `none` the colour is black. Without a value there is
    /// no alpha.
    func testAlphaIsReadAsMkgmapReadsIt() {
        func colour(_ line: String) -> String?? {
            TypSource.parse("[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\(line)\n[end]").section(.polygon, 0x01)?.colours
                .first
        }
        XCTAssertEqual(colour("\"1 c #FF0000\" alpha=2 alpha=8"), "#FF000077")
        XCTAssertEqual(colour("\"1 c #FF0000\" Alpha=8"), "#FF0000")
        XCTAssertEqual(colour("\"1 c #FF0000\" alpha=8;"), "#FF000077")
        XCTAssertEqual(colour("\"1 c #FF0000\" alpha=15"), .some(nil))
        XCTAssertEqual(colour("\"1 c none\" alpha=0"), "#000000")
        XCTAssertEqual(colour("\"1 c #FF0000FF\""), "#FF0000")
    }
}
