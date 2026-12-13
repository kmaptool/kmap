import XCTest

@testable import kmap

final class TypdumpAnswerTests: XCTestCase {
    private var listing: TypdumpAnswer {
        TypdumpAnswer(
            name: "a.typ",
            typ: TypBinary(
                codePage: 1252,
                familyID: 6324,
                productID: 1,
                polygons: [element(.polygon, 0x01, "#111111")],
                lines: [element(.line, 0x01, "#222222"), element(.line, 0x02, "#333333")],
                points: [],
                drawOrder: [(code: 0x01, level: 4)]
            )
        )
    }

    private func element(_ kind: MapElementKind, _ type: Int, _ colour: String) -> TypBinary.Element {
        TypBinary.Element(
            kind: kind,
            type: type,
            subtype: 0,
            colours: [colour, nil],
            bitmap: nil,
            bitmapHeight: 0,
            dayImage: nil,
            nightImage: nil,
            labels: [],
            fontStyle: nil,
            dayLabelColour: nil,
            nightLabelColour: nil,
            lineWidth: kind == .line ? 3 : nil,
            borderWidth: kind == .line ? 1 : nil,
            usesOrientation: false,
            exact: true
        )
    }

    private func lines(_ kinds: [MapElementKind], only types: Set<Int> = [], drawOrder: Bool = false) -> [String] {
        let out = CLICapture.of { _ = listing.give(kinds, only: types, drawOrder: drawOrder) }.out
        return Array(out.split(separator: "\n").map(String.init).dropFirst(3))
    }

    func testOnlyTheAskedKindsAndTypesAreListed() {
        XCTAssertEqual(lines([]), [])
        XCTAssertEqual(
            lines([.line]),
            ["@@ lines", "  0x00001  #222222 —  w3  b1", "  0x00002  #333333 —  w3  b1"]
        )
        XCTAssertEqual(
            lines([.polygon, .line, .point], only: [0x01]),
            ["@@ polygons", "  0x00001  #111111 —", "@@ lines", "  0x00001  #222222 —  w3  b1"]
        )
        XCTAssertEqual(lines([], drawOrder: true), ["@@ " + t("draw order"), "  0x00001  level 4"])
    }

    func testATypeThatIsNotThereIsAFailure() {
        let cases: [(type: Int?, code: Int32)] = [(nil, 0), (0x02, 0), (0x7F, CLIExit.failed)]
        for (type, code) in cases {
            let types = Set([type].compactMap { $0 })
            _ = CLICapture.of { XCTAssertEqual(listing.give([.line], only: types, drawOrder: false), code) }
        }
    }
}
