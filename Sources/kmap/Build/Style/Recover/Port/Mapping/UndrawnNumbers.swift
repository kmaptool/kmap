/// The numbers of ours that their map draws no kind of objects with: no picture is theirs. Of a number
/// for many kinds 1 that is drawn is enough.
struct UndrawnNumbers {
    let numbers: Set<Int>

    private let kind: MapElementKind
    /// By number and meaning.
    private let counts: [Int: [String: GroundCount]]

    /// - Parameters:
    ///   - codes: our numbers of each meaning. A cemetery that is a wood too tells of the woods.
    ///   - close: our numbers that are always drawn at the closest zoom. The count is of it.
    init(
        _ counts: [GroundKind: GroundCount],
        _ kind: MapElementKind,
        codes: [String: Set<Int>],
        close: Set<Int>
    ) {
        // As in `NumberBallot`, the objects of the number itself go first.
        var own: [Int: [String: GroundCount]] = [:], further: [Int: [String: GroundCount]] = [:]
        for (one, count) in counts {
            for number in one.given.numbers where close.contains(number) {
                if one.given.isOwn(number) {
                    own[number, default: [:]].merge([one.tag: count], uniquingKeysWith: +)
                } else {
                    further[number, default: [:]].merge([one.tag: count], uniquingKeysWith: +)
                }
            }
        }
        let counts = further.merging(own) { $1 }
        self.kind = kind
        self.counts = counts
        numbers = Set(
            counts.filter { number, byTag in
                Self.isLeftOut(byTag, kind) { tag in
                    [tag, "\(DeriveKeys.key(of: tag))=*"].contains { codes[$0]?.contains(number) == true }
                }
            }.keys
        )
    }

    /// Whether their map leaves out the objects of a number with these meanings: grass may share its
    /// number with a meadow that is drawn.
    func isLeftOut(_ number: Int, of meanings: [String]) -> Bool {
        let meant = (counts[number] ?? [:]).filter { tag, _ in
            meanings.contains(tag) || meanings.contains("\(DeriveKeys.key(of: tag))=*")
        }
        return Self.isLeftOut(meant, kind) { _ in true }
    }

    /// Nil where too few objects tell.
    func isDrawnOnlyFurtherOut(_ number: Int) -> Bool? {
        let told = counts[number]?.values.reduce(GroundCount(), +)
        return told?.isTelling == true ? told?.isDrawnOnlyFurtherOut(kind) : nil
    }

    /// - Parameter isMeant: whether the number is for the meaning, so that drawn it is enough.
    private static func isLeftOut(
        _ byTag: [String: GroundCount],
        _ kind: MapElementKind,
        isMeant: (String) -> Bool
    ) -> Bool {
        byTag.values.reduce(GroundCount(), +).isLeftOut(kind)
            && !byTag.contains { isMeant($0.key) && $0.value.isDrawn(kind) }
    }
}
