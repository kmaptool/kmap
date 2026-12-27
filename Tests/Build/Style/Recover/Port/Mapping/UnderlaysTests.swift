import XCTest

@testable import kmap

final class UnderlaysTests: XCTestCase {
    func testABlankNumberThatMostlyLiesUnderAPictureTellsNothing() {
        func rung(_ code: Int, _ look: TheirLook, _ extent: Double) -> TheirRung {
            TheirRung(code: code, look: look, finest: 24, coarsest: 24, seen: Sighting(count: 9, extent: extent))
        }
        func given(_ number: Int) -> RuledNumbers { RuledNumbers(numbers: [number], own: number, isCertain: true) }
        let underlays = Underlays(
            [
                "highway=secondary": [(given(1), [rung(0x0c, .blank, 385), rung(0x11f16, .picture, 228)])],
                "highway=residential": [(given(2), [rung(0x0c, .blank, 100), rung(0x11f17, .picture, 264)])],
                "highway=tertiary": [(given(3), [rung(0x0c, .blank, 118)])],
                "waterway=stream": [(given(4), [rung(0x18, .blank, 900), rung(0x1f, .picture, 30)])],
                "natural=reef": [(given(6), [rung(0x19, .blank, 60), rung(0x20, .picture, 9000)])],
                "natural=shoal": [(given(7), [rung(0x19, .blank, 500)])],
                "place=village": [(given(5), [rung(0x03, .device, 50), rung(0x10, .picture, 90)])]
            ],
            .line
        )
        XCTAssertTrue(underlays.contains(0x0c))
        XCTAssertFalse(underlays.contains(0x18), "blank in most objects is the look")
        XCTAssertFalse(underlays.contains(0x19), "a picture of many covers 60 of them at most")
        XCTAssertFalse(underlays.contains(0x03), "the receiver draws it")
        XCTAssertFalse(underlays.contains(0x11f16))
    }
}
