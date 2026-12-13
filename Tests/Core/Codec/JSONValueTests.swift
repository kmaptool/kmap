import XCTest

@testable import kmap

final class JSONValueTests: XCTestCase {
    func testKeysAreSortedSoTheSameValueIsAlwaysTheSameBytes() {
        let value: JSONValue = ["b": 2, "a": 1, "c": ["z": true, "y": nil]]
        XCTAssertEqual(value.line(), #"{"a":1,"b":2,"c":{"y":null,"z":true}}"#)
    }

    func testSlashesAreNotEscapedSoAPathReadsAsAPath() {
        XCTAssertEqual(JSONValue.string("/Users/x/map.img").line(), #""/Users/x/map.img""#)
    }

    func testANumberThatIsNoneCostsItselfAlone() {
        XCTAssertEqual(JSONValue.object(["a": .double(.infinity), "b": 1]).line(), #"{"a":null,"b":1}"#)
    }

    func testAnOptionalBecomesNullRatherThanGoingMissing() {
        XCTAssertEqual(JSONValue.of(nil as String?), .null)
        XCTAssertEqual(JSONValue.of("here"), .string("here"))
        // JSON has no infinity.
        XCTAssertEqual(JSONValue.of(Double.infinity), .null)
    }
}
