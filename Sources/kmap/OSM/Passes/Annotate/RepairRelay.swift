/// Hands the repairs of the regions of a map on, each to the next one: an object on a border is in
/// 2 extracts, and is repaired as in 1.
struct RepairRelay: Sendable {
    /// The regions by number, as they are planned.
    private let order: [Int]
    private let gates: [Gate<RegionRepairs>]

    init(order: [Int]) {
        self.order = order
        gates = order.map { _ in Gate() }
    }

    /// Of every region that has finished with all before it.
    var all: RegionRepairs { order.reversed().firstResult { gates[$0].opened } ?? RegionRepairs() }

    /// Whether a region is planned after this one.
    func hasNext(_ region: Int) -> Bool { order.last != region }

    /// Opens with the repairs of all the regions before. Nil for the first one.
    func before(_ region: Int) -> Gate<RegionRepairs>? {
        order.prefix { $0 != region }.last.map { gates[$0] }
    }

    /// Each region has to, also after a failure: the next one waits for it.
    func finish(_ region: Int, with repairs: RegionRepairs) {
        guard let before = before(region) else { return gates[region].open(repairs) }
        before.whenOpen { [gate = gates[region]] earlier in gate.open(earlier + repairs) }
    }
}
