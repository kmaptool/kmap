import Foundation

/// The areas of 1 block's nodes.
struct NodeScan: OSMSink {
    let wantedParts: OSMParts = .nodes
    private(set) var ids: [Int64] = []
    private(set) var values: [UInt16] = []
    /// Nodes on a shared line: `areas` is named once the block is taken in.
    private(set) var shared: [(at: Int, areas: AreaHits)] = []
    /// Nodes in a neighbour's band, by their place in `bands`.
    private(set) var banded: [(at: Int, band: Int)] = []
    private(set) var bands: [AreaBand] = []

    private let lookup: AreaLookup
    private var bandIndex: [AreaBand: Int] = [:]
    private var lastBand = 0

    init(lookup: AreaLookup) {
        self.lookup = lookup
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        let point = MapPoint(lat: MapUnits.of(lat), lon: MapUnits.of(lon))
        let hits = lookup.areas(at: point)
        ids.append(id)
        if hits.count == 0 {
            values.append(AreaNames.outside(on: lookup.sides(of: point)))
            return
        } else {
            let shape = lookup.shapeAreas(at: point, widening: hits)
            if shape.count > hits.count {
                banded.append((values.count, number(of: AreaBand(strict: hits.inOrder, shape: shape.inOrder))))
                values.append(AreaNames.outside)
                return
            }
        }
        if hits.count > 1 { shared.append((values.count, hits.inOrder)) }
        values.append(hits.count == 1 ? hits.first : AreaNames.outside)
    }

    mutating func clear() {
        ids.removeAll(keepingCapacity: true)
        values.removeAll(keepingCapacity: true)
        shared.removeAll(keepingCapacity: true)
        banded.removeAll(keepingCapacity: true)
        bands.removeAll(keepingCapacity: true)
        bandIndex.removeAll(keepingCapacity: true)
        lastBand = 0
    }

    private mutating func number(of band: AreaBand) -> Int {
        // Neighbouring nodes mostly share one.
        if lastBand < bands.count, bands[lastBand] == band { return lastBand }
        if let known = bandIndex[band] {
            lastBand = known
        } else {
            bands.append(band)
            lastBand = bands.count - 1
            bandIndex[band] = lastBand
        }
        return lastBand
    }
}
