import Foundation

/// Springs tagged `amenity=drinking_water` go on to the spring rules; wells, taps and geysers are
/// named.
struct WaterSourcePass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let well = words("water.well-suffix")
        let wellAlone = words("water.well")
        let tap = words("water.tap-suffix")
        let tapAlone = words("water.tap")
        let geyserAlone = words("water.geyser")
        let marker = "# --- kmap: natural water sources"
        let rules = """
            \(marker) ---------------------------------------
            # No type, so these go on to the spring rules.

            amenity=drinking_water & natural=spring { delete amenity }
            amenity=drinking_water & source_ref='http://rodnik.crimea.ua/' \
            { set natural='spring'; delete amenity }

            # A well is said in its label, unless its name says it, as "Old Well" does.
            man_made=water_well & \(JavaPattern.nameSaying(words("water.well-stem"))) { name '${name}' } [0x6414 resolution 24]
            man_made=water_well & name=* { name '${name} (\(well))' } [0x6414 resolution 24]
            man_made=water_well & name!=* { name '\(wellAlone)' } [0x6414 resolution 24]
            man_made=water_tap & name=* { name '${name} (\(tap))' }
            man_made=water_tap & name!=* { name '\(tapAlone)' }

            # No stock rule draws a geyser. 0x65 is Garmin's hydrography.
            natural=geyser & name=* { name '${name}' } [0x6509 resolution 24]
            natural=geyser & name!=* { name '\(geyserAlone)' } [0x6509 resolution 24]
            """

        switch try files.insert(
            rules,
            marked: marker,
            beforeLineWith: "amenity=drinking_water [0x5000",
            into: "points"
        ) {
        case .added:
            log.append("natural water sources separated from taps")
        case .missingAnchor:
            log.warn(
                "the stock amenity=drinking_water rule was not found — water sources"
                    + " left as they are"
            )
        case .leftAlone:
            break
        }
    }
}
