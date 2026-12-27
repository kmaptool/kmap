/// How closely the numbers of 1 kind of ours and theirs go together over all objects.
struct NumberBonds {
    private struct Pair: Hashable {
        let ours: Int
        let theirs: Int
    }

    private var together: [Pair: Double] = [:]
    private var ours: [Int: Double] = [:]
    private var theirs: [Int: Double] = [:]

    /// - Parameter shares: by meaning, what drew the objects of each set of numbers.
    init(_ shares: [String: [(ruled: RuledNumbers, rungs: [TheirRung])]]) {
        for (ruled, rungs) in shares.values.joined() {
            for rung in rungs {
                let count = Double(rung.seen.count)
                theirs[rung.code, default: 0] += count
                for number in ruled.numbers {
                    ours[number, default: 0] += count
                    together[Pair(ours: number, theirs: rung.code), default: 0] += count
                }
            }
        }
    }

    /// From 0, never on 1 object, to 1.
    func strength(_ number: Int, _ code: Int) -> Double {
        guard let both = together[Pair(ours: number, theirs: code)], let mine = ours[number], let other = theirs[code]
        else { return 0 }
        return both * both / (mine * other)
    }
}
