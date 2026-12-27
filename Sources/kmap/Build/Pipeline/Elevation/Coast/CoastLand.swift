import Foundation

/// The land in a file of the coastline data: closed ways, each island 1 of its own.
struct CoastLand: OSMSink {
    let wantedParts: OSMParts = .ways

    private var ways: [[Int64]] = []

    static func rings(in file: URL) throws -> [OutlineRing] {
        let reader = PBFReader(url: file)
        var land = CoastLand()
        try reader.read(into: &land)
        let places = try NodePlacesReader(reader: reader).places(of: IDSort.unique(of: land.ways))
        return land.ways.map { way in
            OutlineRing(points: way.compactMap { places.place(of: $0).map { (lon: $0.lon, lat: $0.lat) } })
        }
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let isLand = zip(keys, values).contains { block.text(Int($0)) == "natural" && block.text(Int($1)) == "land" }
        if isLand { ways.append(Array(refs)) }
    }
}
