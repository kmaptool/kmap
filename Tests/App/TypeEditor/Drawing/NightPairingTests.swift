import XCTest

@testable import kmap

@MainActor
final class NightPairingTests: XCTestCase {
    func testTheNightFollowsTheDaysPixels() async {
        let day = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 3,
            charsPerPixel: 1,
            palette: [(key: "a", colour: "#FF0000"), (key: "b", colour: "#00FF00"), (key: "c", colour: "#0000FF")],
            rows: ["ac"]
        )
        let night = XpmBlock(
            width: 1,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: "#110000"), (key: "b", colour: "#001100")],
            rows: ["a"]
        )
        let joined = NightPairing.night(night, onTheDrawingOf: day)
        XCTAssertEqual(joined.width, 2)
        XCTAssertEqual(joined.rows, ["ac"])
        XCTAssertEqual(joined.palette.map(\.colour), ["#110000", "#001100", "#0000FF"])
    }

    func testANightIsPairedWithTheDayByItsPixels() async {
        let day = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: nil), (key: "b", colour: "#FF0000")],
            rows: ["ab"]
        )
        let reordered = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["yx"]
        )
        let paired = NightPairing.aligned(reordered, to: day)
        XCTAssertEqual(paired?.rows, ["ab"])
        XCTAssertEqual(paired?.palette.map(\.colour), ["#222222", "#110000"])

        let apart = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["xx"]
        )
        XCTAssertNotNil(NightPairing.aligned(apart, to: day), "2 day colours under 1 night one pair")
        let split = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: nil), (key: "b", colour: "#FF0000")],
            rows: ["aa"]
        )
        let night = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["xy"]
        )
        XCTAssertNil(NightPairing.aligned(night, to: split), "1 day colour under 2 night ones")
    }
}
