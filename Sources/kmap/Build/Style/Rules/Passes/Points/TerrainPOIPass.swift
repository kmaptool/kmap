import Foundation

/// Fords, shelters by kind, and mountain passes.
struct TerrainPOIPass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: terrain POIs"
        let ford = words("terrain.ford")
        let stones = words("terrain.stones")
        let pass = words("terrain.pass")

        let shelter = words("terrain.shelter")
        let hut = words("terrain.hut")
        let rock = words("terrain.rock-shelter")
        let leanTo = words("terrain.lean-to")
        let gazebo = words("terrain.gazebo")
        let picnic = words("terrain.picnic-shelter")
        let sun = words("terrain.sun-shelter")

        func named(
            _ condition: String,
            keep: String,
            alone: String,
            type: String
        ) -> String {
            "\(condition) & name=* { name '${name} (\(keep))' } [\(type) resolution 24]\n"
                + "\(condition) & name!=* { name '\(alone)' } [\(type) resolution 24]"
        }

        let rules = """
            \(marker) -----------------------------------------------
            # The stock style draws only a hut.

            \(named("ford=stepping_stones", keep: stones, alone: "\(ford) (\(stones))",
                 type: "0x6514"))
            ford=yes | ford=stream { name '${name|def:\(ford)}' } [0x6514 resolution 24]

            mountain_pass=yes | natural=saddle { name '${name|def:\(pass)}' } [0x6613 resolution 24]

            # Not shelters from the weather.
            amenity=shelter & shelter_type=public_transport { delete amenity }
            amenity=shelter & shelter_type=changing_rooms { delete amenity }

            # Enclosed.
            \(named("amenity=shelter & shelter_type=basic_hut", keep: hut.lowercased(),
                 alone: hut, type: "0x2b06"))
            \(named("amenity=shelter & shelter_type=weather_shelter", keep: shelter.lowercased(),
                 alone: shelter, type: "0x2b06"))
            \(named("amenity=shelter & shelter_type=rock_shelter", keep: rock,
                 alone: "\(shelter) (\(rock))", type: "0x2b06"))

            # A roof on posts.
            \(named("amenity=shelter & shelter_type=lean_to", keep: leanTo, alone: picnic,
                 type: "0x2b05"))
            \(named("amenity=shelter & shelter_type=gazebo", keep: gazebo.lowercased(),
                 alone: gazebo, type: "0x2b05"))
            \(named("amenity=shelter & (shelter_type=picnic_shelter"
                 + " | shelter_type=picnic_shelters | shelter_type=roof)",
                 keep: leanTo, alone: picnic, type: "0x2b05"))
            \(named("amenity=shelter & shelter_type=sun_shelter", keep: leanTo, alone: sun,
                 type: "0x2b05"))

            # Of no known kind.
            amenity=shelter { name '${name|def:\(shelter)}' } [0x2b06 resolution 24]
            """

        guard try files.insertBeforeFinalize(rules, marked: marker, into: "points") else { return }
        log.append("fords, shelters and mountain passes typed")
    }
}
