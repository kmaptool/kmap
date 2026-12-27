import Foundation

/// Adds to the label of a spring that it is undrinkable, to be boiled or drying up.
struct SpringPass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: spring variants"

        let spring = words("spring.name")
        let undrinkable = words("spring.undrinkable")
        let boil = words("spring.boil")
        let intermittent = words("spring.intermittent")
        let seasonal = words("spring.seasonal")

        let rules = """
            \(marker) --------------------------------------------
            # Drawn as 0x6511. A GPSMAP 67 does not show the type on its card, so the label says it.

            # A name that says it is not told again.

            natural=spring & drinking_water=no & \(JavaPattern.nameSaying(words("spring.undrinkable-stem"))) { name '${name}' } [0x6517 resolution 24]
            natural=spring & drinking_water=no \
            { name '${name|def:\(spring)} (\(undrinkable))' } [0x6517 resolution 24]
            natural=spring & drinking_water=boil & \(JavaPattern.nameSaying(words("spring.boil-stem"))) { name '${name}' } [0x6517 resolution 24]
            natural=spring & drinking_water=boil \
            { name '${name|def:\(spring)} (\(boil))' } [0x6517 resolution 24]
            natural=spring & intermittent=yes & \(JavaPattern.nameSaying(words("spring.intermittent-stem"))) { name '${name}' } [0x6516 resolution 24]
            natural=spring & intermittent=yes \
            { name '${name|def:\(spring)} (\(intermittent))' } [0x6516 resolution 24]
            natural=spring & seasonal=yes & \(JavaPattern.nameSaying(words("spring.seasonal-stem"))) { name '${name}' } [0x6515 resolution 24]
            natural=spring & seasonal=yes \
            { name '${name|def:\(spring)} (\(seasonal))' } [0x6515 resolution 24]
            # Tagged `amenity=drinking_water` too.
            natural=spring & kmap:drinking=yes & name!=* { name '\(words("spring.drinking"))' }
            """
        // First match wins, so ahead of the stock rule.
        switch try files.insert(
            rules,
            marked: marker,
            beforeLineWith: "natural=spring [0x6511",
            into: "points"
        ) {
        case .added:
            log.append("spring variants added to the rule set")
        case .missingAnchor:
            log.warn("the stock natural=spring rule was not found — spring variants skipped")
        case .leftAlone:
            break
        }
    }
}
