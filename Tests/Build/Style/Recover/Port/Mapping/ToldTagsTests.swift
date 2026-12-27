import XCTest

@testable import kmap

final class ToldTagsTests: PortTestCase {
    func testOnlyTheTagsThatRulesAskForAreKept() throws {
        let root = try folder(
            points: """
                a=1 & (b=* | !(c=2)) {set made='${source}'; set idle='${free}'} [0x01 resolution 24 continue]
                made=x & d>5 [0x02 resolution 24]
                """
        )
        let rules = ObjectNumbers(directory: root)
        let tags = ["a": "1", "b": "2", "c": "3", "d": "4", "source": "5", "free": "6", "other": "7"]
        XCTAssertEqual(
            rules.told(.point).of(tags),
            ["a": "1", "b": "", "c": "3", "d": "4", "source": "5", "free": ""]
        )
        XCTAssertEqual(rules.told(.line).of(tags), [:])
    }
}
