@testable import kmap

extension PortMapping {
    /// Objects of 1 size.
    init(
        codesByTag: [String: [String: Int]],
        rules: RuleSetIndex,
        theirZooms: [String: [Int: Int]] = [:],
        theirTyp: TypSource? = nil,
        byNumbers: [String: [RuledNumbers: [String: Sighting]]] = [:]
    ) {
        self.init(
            codesByTag: codesByTag,
            theirExtents: codesByTag.mapValues { $0.mapValues(Double.init) },
            rules: rules,
            theirZooms: theirZooms,
            theirTyp: theirTyp,
            byNumbers: byNumbers.mapValues { shares in
                shares.mapValues { $0.mapValues { Sighting(count: $0.count, extent: Double($0.count)) } }
            }
        )
    }
}
