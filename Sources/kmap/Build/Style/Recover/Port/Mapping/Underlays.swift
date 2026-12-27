/// Their blank numbers that lie under 1 with a picture, as a road for routing under the line that
/// is seen. They are no evidence of the look.
struct Underlays {
    private let codes: Set<Int>

    /// - Parameter shares: by meaning, what drew the objects of each set of numbers.
    init(_ shares: [String: [(ruled: RuledNumbers, rungs: [TheirRung])]], _ kind: MapElementKind) {
        var all: [Int: Double] = [:], over: [Int: Double] = [:]
        for (_, rungs) in shares.values.joined() {
            let picture = rungs.filter { $0.look == .picture }.map { $0.seen.amount(kind) }.max() ?? 0
            for rung in rungs where rung.look == .blank {
                let blank = rung.seen.amount(kind)
                all[rung.code, default: 0] += blank
                // The picture may be of others of these objects.
                over[rung.code, default: 0] += min(picture, blank)
            }
        }
        codes = Set(all.filter { TheirLook.isPicture(seen: over[$0.key] ?? 0, bare: $0.value) }.keys)
    }

    func contains(_ code: Int) -> Bool { codes.contains(code) }
}
