import XCTest

@testable import kmap

final class RoadWidthsTests: PortTestCase {
    func testNoRoadIsDrawnWiderThanTheClassAboveIt() throws {
        let rules = try index(
            lines: """
                highway=motorway [0x01 road_class=4 road_speed=7 resolution 14]
                highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
                """
        )
        let theirs = TypSource.parse(
            """
            ; -*- coding: UTF-8 -*-
            [_line]
            Type=0x11f14
            Xpm="0 0 1 0"
            "! c #E17272"
            LineWidth=6
            [end]

            [_line]
            Type=0x10e0b
            Xpm="0 0 1 0"
            "! c #E17272"
            LineWidth=2
            [end]

            [_line]
            Type=0x12100
            Xpm="0 0 1 0"
            "! c #FFFFFF"
            LineWidth=4
            [end]
            """
        )
        let evidence = [
            "highway=motorway": ["L11f14": 900, "L10e0b": 600],
            "highway=residential": ["L12100": 5000]
        ]
        let ported = PortMapping(
            codesByTag: evidence,
            rules: rules,
            theirZooms: [
                "L11f14": [24: 900], "L10e0b": [19: 600],
                "L12100": [24: 5000]
            ],
            theirTyp: theirs
        ).ported()
        let motorway = ported.first { $0.ours == 0x01 }
        let residential = ported.first { $0.ours == 0x06 }
        XCTAssertEqual(motorway?.width, 2)
        XCTAssertEqual(residential?.width, 2)
    }
}
