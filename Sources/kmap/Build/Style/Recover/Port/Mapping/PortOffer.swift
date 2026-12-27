import Foundation

/// 1 picture of theirs offered for 1 number of ours, summed over the meanings it drew there.
struct PortOffer {
    let look: TheirLook
    private(set) var meanings: [(tag: String, count: Int, weight: Double)] = []
    private(set) var witnesses = 0
    /// By `Sighting.amount`.
    private(set) var amount = 0.0
    private(set) var weight = 0.0
    private(set) var width: Int?

    /// The meaning seen most; the first of equals, so runs agree.
    var meaning: String { meanings.max { ($0.count, $1.tag) < ($1.count, $0.tag) }?.tag ?? "" }

    mutating func add(_ tag: String, _ seen: Sighting, _ kind: MapElementKind, width: Int?) {
        let count = seen.count, weight = seen.weight(kind)
        if count > (meanings.map(\.count).max() ?? 0) { self.width = width }
        if let at = meanings.firstIndex(where: { $0.tag == tag }) {
            meanings[at].count += count
            meanings[at].weight += weight
        } else {
            meanings.append((tag, count, weight))
        }
        witnesses += count
        amount += seen.amount(kind)
        self.weight += weight
    }
}
