/// The repair of 1 place, by node and way ids: the extract of the next region has it too.
struct RepairChange: Sendable {
    /// The end, the node that it was merged into before, or the node of a crossing.
    let end: Int64
    var move: (node: Int64, lat: Double, lon: Double)?
    var merge: RepairMerge?
    /// The new nodes of ways. An extract with a way twice has 2 of an id.
    var inserts: [(way: Int64, insert: WayInsert, lat: Double, lon: Double)] = []
    /// The new routes, in metres.
    var links: [(a: Int64, b: Int64, metres: Double)] = []
    var bridge: RepairBridge?
    /// The new end of a lengthened road, on the other line, or the new node of a crossing.
    var landing: (node: Int64, lat: Double, lon: Double)?

    /// With other longitudes for the same places.
    func placed(by longitude: (Double) -> Double) -> RepairChange {
        var change = self
        change.move = move.map { ($0.node, $0.lat, longitude($0.lon)) }
        change.inserts = inserts.map { ($0.way, $0.insert, $0.lat, longitude($0.lon)) }
        change.landing = landing.map { ($0.node, $0.lat, longitude($0.lon)) }
        if let bridge {
            change.bridge?.lon = longitude(bridge.lon)
            change.bridge?.middle.lon = longitude(bridge.middle.lon)
        }
        return change
    }
}
