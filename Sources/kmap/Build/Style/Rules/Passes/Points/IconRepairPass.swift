import Foundation

/// Stock points moved onto the icon of their kind, with lift stations and emergency phones.
struct IconRepairPass: RulePass {
    /// The trailing space keeps the resolution and a comment.
    private static let icons: [(what: String, old: String, new: String)] = [
        ("telephone off the wifi fan", "amenity=telephone [0x2f12 ", "amenity=telephone [0x2f18 "),
        ("emergency phone off the wifi fan", "amenity=emergency_phone [0x2f12 ", "amenity=emergency_phone [0x2f16 "),
        ("memorial off the museum", "historic=memorial [0x2c02 ", "historic=memorial [0x2c12 "),
        ("recycling off the pillar box", "amenity=recycling [0x2f15 ", "amenity=recycling [0x661a "),
        ("taxi off the bus", "amenity=taxi [0x2f17 ", "amenity=taxi [0x2f19 "),
        ("charging off the fuel pump", "amenity=charging_station [0x2f01 ", "amenity=charging_station [0x2f1a "),
        ("ferry to the anchor", "amenity=ferry_terminal [0x2f08 ", "amenity=ferry_terminal [0x2f09 "),
        ("arts centre to the mask", "amenity=arts_centre [0x2c04 ", "amenity=arts_centre [0x2d01 "),
        ("furniture to the plain shop", "shop=furniture [0x2e09 ", "shop=furniture [0x2e0c "),
        ("boat shop to the plain shop", "shop=boat [0x2f09 ", "shop=boat [0x2e0c ")
    ]

    let words: StyleWords

    private var stations: String {
        let station = words("aerialway.station")
        let phone = words("sos.phone")
        return """
            # --- kmap: aerial lift stations ------------------------------------
            aerialway=station & name!=* { name '\(station)' } [0x2f1b resolution 22]
            aerialway=station { name '${name}' } [0x2f1b resolution 22]

            # --- kmap: the modern emergency-phone tag, same badge as the stock rule
            emergency=phone [0x2f16 resolution 22 default_name '\(phone)']
            """
    }

    func apply(to files: RuleFiles, log: Log) throws {
        var repaired = 0
        try files.amend("points") { text in
            for (what, old, new) in Self.icons {
                if RuleText.replace([(old, new)], in: &text) > 0 {
                    repaired += 1
                } else if !text.contains(new) {
                    log.warn("icon repair did not match this mkgmap's style — \(what)")
                }
            }
            if !text.contains("aerialway=station") {
                RuleText.insertBeforeFinalize(stations, into: &text)
                repaired += 1
            }
            return repaired > 0
        }
        if repaired > 0 { log.append("\(repaired) icon binding(s) repaired, lift stations added") }
    }
}
