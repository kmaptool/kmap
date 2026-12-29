import XCTest

@testable import kmap

final class PortPaperTests: XCTestCase {
    func testBrightnessRunsFromBlackToWhite() {
        XCTAssertEqual(PortPaper.brightness(of: "#000000"), 0, accuracy: 1e-9)
        XCTAssertEqual(PortPaper.brightness(of: "#FFFFFF"), 1, accuracy: 1e-9)
        XCTAssertEqual(PortPaper.brightness(of: "ffffff"), 1, accuracy: 1e-9, "the # is optional")
        XCTAssertLessThan(
            PortPaper.brightness(of: "#0000FF"),
            PortPaper.brightness(of: "#00FF00"),
            "green reads brighter than blue"
        )
    }

    func testAnUnreadableColourCountsAsLight() {
        // A style is never called dark on what could not be read.
        for nonsense in ["", "#12", "#GGGGGG", "transparent"] {
            XCTAssertEqual(PortPaper.brightness(of: nonsense), 1, nonsense)
        }
    }

    func testAStyleThatPaintsNothingIsNeitherNightNorDark() {
        let empty = TypSource.parse("[_id]\nFID=1\n[end]\n")
        XCTAssertFalse(PortPaper.paintsNight(empty))
        XCTAssertFalse(PortPaper.drawsDark(empty))
    }
}
