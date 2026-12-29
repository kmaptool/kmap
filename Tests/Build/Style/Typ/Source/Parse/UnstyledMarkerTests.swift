import XCTest

@testable import kmap

final class UnstyledMarkerTests: XCTestCase {
    /// `; kmap:unstyled` lists the types drawn by the device, so a report does not count them as
    /// missing.
    func testAFileCanSayWhichTypesItLeavesToTheDeviceOnPurpose() {
        let source = TypSource.parse(
            """
            ; kmap:unstyled lines 0x01 0x02 0x03 — the road hierarchy, left to the device
            [_line]
            Type=0x16
            Xpm="0 0 1 0"
            "a c #303030"
            [end]
            """
        )
        XCTAssertEqual(source.deliberatelyUnstyled[.line], [0x01, 0x02, 0x03])
        XCTAssertNil(source.deliberatelyUnstyled[.polygon])
    }

    func testTheMarkerNamesItsKindTheWayTheInterfaceDoes() {
        XCTAssertEqual(
            TypSource.parse("; kmap:unstyled polygons 0x0a\n")
                .deliberatelyUnstyled[.polygon],
            [0x0a]
        )
        XCTAssertEqual(
            TypSource.parse("; kmap:unstyled point 0x2a00\n")
                .deliberatelyUnstyled[.point],
            [0x2a00]
        )
    }

    /// Markers of 1 kind add up.
    func testSeveralMarkersForOneKindCombine() {
        let source = TypSource.parse(
            """
            ; kmap:unstyled lines 0x01 0x02 — motorway and trunk
            ; kmap:unstyled lines 0x0b 0x0c — the link roads
            """
        )
        XCTAssertEqual(source.deliberatelyUnstyled[.line], [0x01, 0x02, 0x0b, 0x0c])
    }

    /// A marker with an error is a comment.
    func testAMalformedMarkerIsJustAComment() {
        XCTAssertTrue(TypSource.parse("; kmap:unstyled 0x01\n").deliberatelyUnstyled.isEmpty)
        XCTAssertTrue(TypSource.parse("; kmap:unstyled ways 0x01\n").deliberatelyUnstyled.isEmpty)
        XCTAssertTrue(TypSource.parse("; kmap:unstyled lines\n").deliberatelyUnstyled.isEmpty)
        XCTAssertTrue(TypSource.parse("; a normal comment\n").deliberatelyUnstyled.isEmpty)
    }

    func testTheMarkerIsStillACommentAndSurvivesUntouched() {
        let text = "; kmap:unstyled lines 0x01 — because\n[_line]\nType=0x16\n[end]\n"
        XCTAssertEqual(TypSource.parse(text).text, text)
    }
}
