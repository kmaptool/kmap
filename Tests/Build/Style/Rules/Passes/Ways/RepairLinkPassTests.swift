import XCTest

@testable import kmap

final class RepairLinkPassTests: RuleTestCase {
    /// The stock path rule would draw the link as a trail.
    func testTheLinkAndItsMarkComeFirstAtOneZoom() throws {
        for file in ["lines", "points"] { try files.write("a=b [0x01]\n", to: file) }
        try RepairLinkPass().apply(to: files, log: log)
        let link = try read("lines").components(separatedBy: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }
        XCTAssertEqual(link, ["kmap:repair=* [0x0d road_class=0 road_speed=0 resolution 22]", "a=b [0x01]"])
        let mark = try read("points").components(separatedBy: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }
        XCTAssertEqual(mark, ["kmap:repair=* [0x660b resolution 22]", "a=b [0x01]"])
    }
}
