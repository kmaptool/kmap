import XCTest

@testable import kmap

@MainActor
final class DrawOrderViewTests: LibraryStyleTestCase {
    /// Only a polygon without a section is drawn by the device.
    func testAStyledPolygonIsNotSaidToBeUnstyled() async throws {
        let unknown = try XCTUnwrap((1...0x7f).last { GarminStandard.meaning(.polygon, $0, russian: false) == nil })
        let nameless = String(format: "0x%02x", unknown)
        try changeOutside {
            $0.replacingOccurrences(of: "String=0x00,Background\n", with: "")
                .replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x0a,2\nType=\(nameless),2\n")
                + "\n[_polygon]\nType=\(nameless)\nXpm=\"0 0 1 0\"\n\"a c #F4F4F0\"\n[end]\n"
        }
        let shown = drawn(DrawOrderScreen(document: StyleDocument.load(style))).split(separator: "\n")
        func row(_ code: String) throws -> Substring { try XCTUnwrap(shown.first { $0.contains(code) }, code) }
        let unstyled = t("not styled by this TYP — the device draws its own")
        XCTAssertTrue(try row("0x0a").contains(unstyled))
        for code in ["0x4b", "0x16", "0x51"] { XCTAssertFalse(try row(code).contains(unstyled), code) }
        XCTAssertTrue(try row(nameless).contains(t("no name")))
        let meaning = try XCTUnwrap(GarminStandard.meaning(.polygon, 0x4b, russian: false))
        XCTAssertTrue(try row("0x4b").contains(meaning))
    }
}
