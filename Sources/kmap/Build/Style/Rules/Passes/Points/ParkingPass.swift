import Foundation

struct ParkingPass: RulePass {
    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: parking"

        let services = words("parking.services")
        let parking = words("parking.parking")
        let entrance = words("parking.entrance")
        let customers = words("parking.customers")
        let permit = words("parking.permit")
        let fee = words("parking.fee")
        let layby = words("parking.layby")

        func named(_ condition: String, _ base: String, _ note: String) -> String {
            "\(condition) & name=* { name '${name} (\(note))' }\n"
                + "\(condition) & name!=* { name '\(base) (\(note))' }"
        }

        let rules = """
            \(marker) ---------------------------------------------
            # Ahead of the stock rule, which draws the icon and names only what has no name.

            \(named("amenity=parking & access=customers", parking, customers))
            \(named("amenity=parking & access=permit", parking, permit))
            \(named("amenity=parking & fee=yes", parking, fee))
            amenity=parking & name!=* { name '\(parking)' }
            amenity=parking_entrance & name!=* { name '\(entrance)' }

            # mkgmap's own label is in English.
            highway=services & name!=* { name '\(services)' }

            # A layby as a node, which no stock rule draws. mkgmap draws the area as a parking too.
            highway=rest_area & name=* { name '${name}' } [0x2f0b resolution 24]
            highway=rest_area & name!=* { name '\(layby)' } [0x2f0b resolution 24]
            """

        guard try files.prepend(rules, marked: marker, to: "points")
        else { return }
        log.append("parking labelled in the map's own language")
    }
}
