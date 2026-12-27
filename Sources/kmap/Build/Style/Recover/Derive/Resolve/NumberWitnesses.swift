/// What of theirs drew the objects of each number of ours.
struct NumberWitnesses {
    /// By kind and number: how many objects each code of theirs drew.
    private typealias Counts = [MapElementKind: [Int: [Int: Int]]]

    private var own: Counts = [:]
    private var further: Counts = [:]

    init(_ byNumbers: [String: [RuledNumbers: [String: Sighting]]] = [:]) {
        for shares in byNumbers.values {
            for (given, drawn) in shares where given.isCertain {
                for (key, seen) in drawn {
                    guard let (kind, code) = PortKeys.read(key) else { continue }
                    for number in given.numbers {
                        if given.isOwn(number) {
                            own[kind, default: [:]][number, default: [:]][code, default: 0] += seen.count
                        } else {
                            further[kind, default: [:]][number, default: [:]][code, default: 0] += seen.count
                        }
                    }
                }
            }
        }
    }

    /// Without the codes seen too little. As in `NumberBallot`, the objects of the number itself go
    /// first.
    func of(_ number: Int, _ kind: ElementKind) -> [Int: Int] {
        let drawn = Self.enough(own[kind.onMap]?[number])
        return drawn.isEmpty ? Self.enough(further[kind.onMap]?[number]) : drawn
    }

    private static func enough(_ drawn: [Int: Int]?) -> [Int: Int] {
        (drawn ?? [:]).filter { $0.value >= DeriveThresholds.fewestWitnesses }
    }
}
