import Foundation

/// In the order tried. The first one with the cell is used.
struct ElevationSources: Sendable {
    let list: [any DEMSource]

    init(_ list: DEMSourceList) {
        self.list = list.ids.compactMap(DEMSources.named)
    }

    var ids: [String] { list.map(\.sourceID) }

    var steps: [ElevationFetchSource] {
        var steps: [ElevationFetchSource] = []
        for source in list {
            switch source.kind {
            case .tiled(let source): steps.append(.tiled(source))
            case .gedtm(let source): steps.append(.gedtm(source))
            case .viewfinder(let source):
                if case .viewfinder(let first, let others)? = steps.last {
                    steps[steps.count - 1] = .viewfinder(first, then: others + [source])
                } else {
                    steps.append(.viewfinder(source, then: []))
                }
            }
        }
        return steps
    }

    /// Whether a source is known to have only sea in the cell.
    func isSea(_ cell: DegreeCell) -> Bool { list.contains { $0.isSea(cell) } }

    /// The cells that no source before this one has.
    func left(_ cells: [DegreeCell], to source: any DEMSource) -> [DegreeCell] {
        let earlier = list.prefix { $0.sourceID != source.sourceID }
        return cells.filter { cell in !earlier.contains { $0.has(cell) } }
    }
}
