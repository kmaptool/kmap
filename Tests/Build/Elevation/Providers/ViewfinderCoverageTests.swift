import XCTest

@testable import kmap

final class ViewfinderCoverageTests: XCTestCase {
    private func names(_ rectangle: String) -> [String] { ViewfinderCoverage.cells(in: rectangle).map(\.name).sorted() }

    /// Quotes of either kind or none, attributes in any order, newlines in a tag.
    func testEveryAreaWithALinkIsAnArchive() throws {
        let page = """
            <html><body><map>
            <area shape="rect" coords="900,400,905,405" href="https://x/A.zip">
            <area href='https://x/B.zip' coords='905,400,910,405'>
            <area
                 coords="910,400,915,405"
                 href=https://x/C.zip>
            <area shape="rect" coords="920,400,925,405">
            </map></body></html>
            """
        XCTAssertEqual(
            ViewfinderCoverage.archives(on: page, at: try XCTUnwrap(URL(string: "https://x/map.htm"))),
            ["https://x/A.zip": ["N09E000"], "https://x/B.zip": ["N09E001"], "https://x/C.zip": ["N09E002"]]
        )
    }

    /// The centre of the map is at 0, 0.
    func testADegreeIs5Pixels() {
        XCTAssertEqual(names("900,445,905,450"), ["N00E000"])
        XCTAssertEqual(names("905,445,910,450"), ["N00E001"])
        XCTAssertEqual(names("900,455,905,460"), ["S02E000"])
        XCTAssertEqual(names("895,445,905,455"), ["N00E000", "N00W001", "S01E000", "S01W001"], "across the equator")
    }

    func testARectangleHasEachCellInIt() {
        XCTAssertEqual(names("900,435,910,445"), ["N01E000", "N01E001", "N02E000", "N02E001"])
        XCTAssertEqual(names("-9999999,-9999999,9999999,9999999").count, 360 * 180, "held to the map")
    }

    func testADamagedRectangleHasNoCells() {
        for rectangle in ["", "900,400,905", "a,b,c,d", "900,450,900,450", "905,450,900,445"] {
            XCTAssertEqual(names(rectangle), [], rectangle)
        }
    }

    func testALinkIsReadFromThePage() throws {
        func archives(_ link: String) throws -> [String] {
            let page = "<area coords=\"900,400,905,405\" href=\"\(link)\">"
            let address = try XCTUnwrap(URL(string: "https://x/maps/map.htm"))
            return Array(ViewfinderCoverage.archives(on: page, at: address).keys)
        }
        XCTAssertEqual(try archives("dem3/L36.zip"), ["https://x/maps/dem3/L36.zip"])
        XCTAssertEqual(try archives("/dem3/L36.zip"), ["https://x/dem3/L36.zip"])
        XCTAssertEqual(try archives("http://y/L36.zip"), ["http://y/L36.zip"])
        for link in ["mailto:a@b", "javascript:open()", "ftp://x/L36.zip", "", "#top", "index.html", "?a=1"] {
            XCTAssertEqual(try archives(link), [], link)
        }
    }

    /// A connection may close in the middle.
    func testAPageWithoutItsEndIsNotWhole() {
        XCTAssertTrue(ViewfinderCoverage.isWhole(Data("<html><area></HTML>\r\n".utf8)))
        XCTAssertFalse(ViewfinderCoverage.isWhole(Data("<html><area></bo".utf8)))
    }
}
