import Foundation

struct RenumberedRule {
    static let all: [RenumberedRule] = [
        // The stock rule makes them a footway. Still routable.
        RenumberedRule(
            name: "steps",
            file: "lines",
            old: """
                highway=steps | highway=corridor | highway=stepping_stones | highway=elevator | highway=escalator | highway=platform
                    {set highway=footway; add bicycle=no}
                """,
            new: """
                # kmap: steps keep a number of their own
                highway=steps [0x0f road_class=0 road_speed=0 resolution 24]
                highway=corridor | highway=stepping_stones | highway=elevator | highway=escalator | highway=platform
                    {set highway=footway; add bicycle=no}
                """
        ),
        RenumberedRule(
            name: "allotments",
            file: "polygons",
            old: "landuse=allotments [0x4e resolution 21]",
            new: "landuse=allotments [0x5a resolution 21]  # kmap: not the orchard's number"
        ),
        RenumberedRule(
            name: "tree row",
            file: "lines",
            old: "natural=tree_row [0x17 resolution 24]",
            new: "natural=tree_row [0x31 resolution 24]  # kmap: not the fence's number"
        ),
        RenumberedRule(
            name: "quarry",
            file: "polygons",
            old: "landuse=quarry [0x0c resolution 19]",
            new: "landuse=quarry [0x0d resolution 19]  # kmap: not the industrial estate's number"
        ),
        RenumberedRule(
            name: "vineyard",
            file: "polygons",
            old: "landuse=vineyard [0x4e resolution 20]",
            new: "landuse=vineyard [0x1b resolution 20]  # kmap: not the orchard's number"
        ),
        RenumberedRule(
            name: "heath",
            file: "polygons",
            old: "natural=heath [0x4f resolution 21]",
            new: "natural=heath [0x1e resolution 21]  # kmap: not the scrub's number"
        ),
        // On a number that routes. `TrailZoomPass` finds it by this text.
        RenumberedRule(
            name: "path",
            file: "lines",
            old: "highway=path [0x16 road_class=0 road_speed=0 resolution 23]",
            new: "highway=path [0x0e road_class=0 road_speed=0 resolution 23]"
                + "  # kmap: not the footway's number"
        ),
        RenumberedRule(
            name: "living street",
            file: "lines",
            old: "highway=living_street [0x06 road_class=0 road_speed=1 resolution 22]",
            new: "highway=living_street [0x10 road_class=0 road_speed=1 resolution 22]"
                + "  # kmap: not the minor road's number"
        ),
        RenumberedRule(
            name: "canal",
            file: "lines",
            old: "waterway=canal [0x1f resolution 21]",
            new: "waterway=canal [0x33 resolution 21]  # kmap: not the river's number"
        ),
        RenumberedRule(
            name: "drain",
            file: "lines",
            old: "waterway=stream | waterway=drain [0x18 resolution 22]",
            new: "waterway=stream [0x18 resolution 22]\n"
                + "waterway=drain [0x34 resolution 22]  # kmap: not the stream's number"
        ),
        RenumberedRule(
            name: "ditch",
            file: "lines",
            old: "waterway=ditch [0x18 resolution 23]",
            new: "waterway=ditch [0x35 resolution 23]  # kmap: not the stream's number"
        ),
        RenumberedRule(
            name: "tram",
            file: "lines",
            old: "(railway=rail | railway=tram | railway=disused | railway=subway | railway=narrow_gauge"
                + " | railway=light_rail | railway=preserved) & !(tunnel=yes)\n    [0x14 resolution 22]",
            new: "railway=tram & !(tunnel=yes) [0x36 resolution 22]  # kmap: not the railway's number\n"
                + "(railway=rail | railway=disused | railway=subway | railway=narrow_gauge"
                + " | railway=light_rail | railway=preserved) & !(tunnel=yes)\n    [0x14 resolution 22]"
        ),
        RenumberedRule(
            name: "tower",
            file: "points",
            old: "man_made=tower | man_made=mast | landmark=chimney [0x6411 resolution 24]",
            new: "man_made=tower [0x6608 resolution 24]  # kmap: not the mast's number\n"
                + "man_made=mast | landmark=chimney [0x6609 resolution 24]  # kmap: not the pylon's number"
        ),
        RenumberedRule(
            name: "hedge",
            file: "lines",
            old: "barrier=wall | barrier=fence | barrier=hedge | barrier=ditch"
                + " {add name='${barrier|subst:\"_=> \"}'} [0x17 resolution 24]",
            // `continue`, so a fenced school is still drawn.
            new: "barrier=hedge {add name='${barrier|subst:\"_=> \"}'} [0x3e resolution 24 continue]"
                + "  # kmap: not the fence's number\n"
                + "barrier=wall | barrier=fence | barrier=ditch"
                + " {add name='${barrier|subst:\"_=> \"}'} [0x17 resolution 24 continue]"
        ),
        RenumberedRule(
            name: "abandoned railway",
            file: "lines",
            old: "railway=abandoned | railway=razed | railway=dismantled [0x17 resolution 23]",
            new: "railway=abandoned | railway=razed | railway=dismantled [0x3f resolution 23]"
                + "  # kmap: not the fence's number"
        ),
        RenumberedRule(
            name: "taxiway",
            file: "lines",
            old: "(aeroway=taxiway | aeroway=taxilane) & area!=yes {name '${ref}'} [0x27 resolution 24 continue]",
            new: "(aeroway=taxiway | aeroway=taxilane) & area!=yes {name '${ref}'} [0x10900 resolution 24 continue]"
                + "  # kmap: not the runway's number"
        ),
        RenumberedRule(
            name: "sports centre",
            file: "polygons",
            old: "leisure=sports_center | leisure=sports_centre [0x19 resolution 20]",
            new: "leisure=sports_center | leisure=sports_centre [0x33 resolution 20]  # kmap: not the pitch's number"
        ),
        RenumberedRule(
            name: "stadium",
            file: "polygons",
            old: "leisure=stadium [0x19 resolution 20]",
            new: "leisure=stadium [0x33 resolution 20]  # kmap: not the pitch's number"
        ),
        RenumberedRule(
            name: "construction",
            file: "polygons",
            old: "landuse=construction [0x0c resolution 21]",
            new: "landuse=construction [0x34 resolution 21]  # kmap: not the industrial estate's number"
        ),
        RenumberedRule(
            name: "landfill",
            file: "polygons",
            old: "landuse=landfill [0x0c resolution 20]",
            new: "landuse=landfill [0x35 resolution 20]  # kmap: not the industrial estate's number"
        ),
        RenumberedRule(
            name: "ruins",
            file: "points",
            old: "historic=archaeological_site | historic=ruins [0x2c02 resolution 24]",
            new: "historic=archaeological_site | historic=ruins [0x2c10 resolution 24]  # kmap: not the museum's number"
        ),
        RenumberedRule(
            name: "historic sight",
            file: "points",
            old: "tourism=attraction & historic=* [0x2c02 resolution 24]",
            new: "tourism=attraction & historic=* [0x2c10 resolution 24]  # kmap: not the museum's number"
        ),
        RenumberedRule(
            name: "bunker",
            file: "points",
            old: "military=bunker [0x2c02 resolution 24]",
            new: "military=bunker [0x2c10 resolution 24]  # kmap: not the museum's number"
        ),
        RenumberedRule(
            name: "hamlet",
            file: "points",
            old: "place=hamlet                     & name=* [0x0b00 resolution 24]",
            new: "place=hamlet                     & name=* [0x0d00 resolution 24]  # kmap: not the locality's number"
        )
    ]

    let name: String
    let file: String
    let old: String
    let new: String
}
