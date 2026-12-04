import Foundation

/// Ground cover off the 10 km zoom, main roads and borders on the overview map.
struct OverviewPass: RulePass {
    private static let roads: [(rule: String, from: Int, to: Int)] = [
        ("highway=motorway & mkgmap:fast_road=yes [0x01 road_class=4 road_speed=7", 14, 13),
        ("highway=motorway [0x01 road_class=4 road_speed=7", 15, 14),
        ("highway=trunk & mkgmap:fast_road=yes [0x02 road_class=4 road_speed=5", 15, 14),
        ("highway=trunk [0x02 road_class=4 road_speed=5", 18, 15),
        ("highway=primary & mkgmap:fast_road=yes [0x03 road_class=4 road_speed=4", 17, 15),
        ("highway=primary [0x03 road_class=3 road_speed=4", 19, 16),
        ("boundary=national [0x1e", 17, 14)
    ]

    let words: StyleWords

    /// The textures wait for the zoom of the paths; the floors stay.
    private var cover: [(old: String, new: String)] {
        let textured =
            ForestRules(words: words).lines(resolution: 18) + [
                "landuse=forest | landuse=wood [0x50 resolution 18]", "natural=scrub [0x4f resolution 18]",
                "natural=wood [0x50 resolution 18]"
            ]
        let plain = [
            "natural=scree | natural=shingle [0x54 resolution 18]",
            "natural=bare_rock | natural=rock & area=yes | natural=stone [0x56 resolution 18]",
            "natural=grassland [0x55 resolution 18]", "waterway=river [0x1f resolution 18]"
        ]
        return textured.map { ($0, $0.dropLast(3) + "22]") } + plain.map { ($0, $0.dropLast(3) + "19]") }
    }

    func apply(to files: RuleFiles, log: Log) throws {
        let cover = cover
        let roads = Self.roads.map { ("\($0.rule) resolution \($0.from)]", "\($0.rule) resolution \($0.to)]") }
        var moved = 0, lowered = 0
        for file in ["polygons", "lines"] {
            moved += try files.replace(cover, in: file)
            lowered += try files.replace(roads, in: file)
        }
        if moved > 0 { log.append("\(moved) ground-cover rule(s) moved off the ten-kilometre zoom") }
        if lowered > 0 { log.append("\(lowered) road rule(s) lowered onto the overview submap") }
    }
}
