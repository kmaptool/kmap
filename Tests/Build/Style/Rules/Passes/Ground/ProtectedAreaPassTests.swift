import XCTest

@testable import kmap

final class ProtectedAreaPassTests: RuleTestCase {
    private let areas = ["boundary=national_park", "boundary=protected_area", "leisure=nature_reserve"]

    func testEveryAreaHasTheHatchAndTheOutlineFromOneZoom() throws {
        try files.write("leisure=nature_reserve [0x16 resolution 19]\n", to: "polygons")
        try files.write("a=b [0x01]\n", to: "lines")
        try ProtectedAreaPass().apply(to: files, log: log)
        let fills = try read("polygons"), edges = try read("lines").components(separatedBy: "\n")
        XCTAssertFalse(fills.contains("resolution 19"), "the stock rule starts there too")
        for area in areas {
            XCTAssertTrue(fills.contains("\n\(area) [0x16 resolution 18]\n"), area)
            // The mark keeps a way with 2 of the tags to 1 outline. Without `continue` the outline
            // would end the way before the fill.
            XCTAssertTrue(
                edges.contains {
                    $0.hasPrefix("\(area) & kmap:zone_edge!=* {")
                        && $0.hasSuffix("[0x19 resolution 18 continue with_actions]")
                },
                area
            )
        }
    }
}
