import Foundation

struct NodePlacer {
    private enum Step { case count, assign }

    private struct NodeCounter: OSMSink {
        let wantedParts: OSMParts = .nodes
        var nodes = 0

        mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
            nodes += 1
        }
    }

    /// Room for nodes the density did not count: growing the table would hold it twice.
    private static let fringeShare = 16, fringeFloor = 1024

    let inputs: SplitInputs
    let lookup: AreaLookup
    let log: (String) -> Void

    /// - Parameter counted: nil when nothing has read the inputs yet.
    func place(counted: Int?, report: ProgressReport = .silent) throws -> NodeAreas {
        let course = ProgressCourse<Step>([(.count, counted == nil ? 1 : 0), (.assign, 1)])
        let expected =
            try counted.map { $0 + $0 / Self.fringeShare + Self.fringeFloor }
            ?? count(report: report.part(.count, of: course))
        let nodes = NodeAreas(expecting: expected)
        for index in inputs.indices {
            try inputs.reader(index, reporting: report.part(.assign, of: course)).readInOrder(
                make: { NodeScan(lookup: lookup) },
                apply: { Self.take(&$0, into: nodes) }
            )
            if !nodes.table.endFile() {
                log("\(inputs.urls[index].lastPathComponent) holds nodes out of order or twice, which takes longer")
            }
        }
        guard !nodes.names.isFull else { throw SplitTrouble.tooManyTileSets }
        nodes.table.seal()
        return nodes
    }

    /// In the file's order, which the naming depends on.
    private static func take(_ scan: inout NodeScan, into nodes: NodeAreas) {
        let base = nodes.table.count
        nodes.table.append(ids: scan.ids, values: scan.values)
        for (at, areas) in scan.shared {
            nodes.table.replaceValue(at: base + at, with: nodes.names.name(areas))
        }
        let named = scan.bands.map { nodes.names.name($0) }
        for (at, band) in scan.banded {
            nodes.table.replaceValue(at: base + at, with: named[band])
        }
        scan.clear()
    }

    private func count(report: ProgressReport) throws -> Int {
        var counter = NodeCounter()
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).read(into: &counter)
        }
        return counter.nodes
    }
}
