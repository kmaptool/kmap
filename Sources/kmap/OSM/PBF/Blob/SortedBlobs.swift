import Foundation

/// The parts of the blobs of a file whose header states the order: nodes, ways, relations. A few
/// blobs are read to find where the ways and the relations start.
struct SortedBlobs {
    private let blobs: [UnsafeRawBufferPointer]
    private var inflated = InflatedBlob()
    private var buffers = DecodeBuffers()
    private var seen: [Int: OSMParts] = [:]

    init(_ blobs: [UnsafeRawBufferPointer]) { self.blobs = blobs }

    /// Whether no part comes after a later one. Blobs without objects may be anywhere.
    static func areInOrder(_ parts: some Sequence<OSMParts>) -> Bool {
        var last = 0
        for held in parts where !held.isEmpty {
            guard held.rawValue.trailingZeroBitCount >= last else { return false }
            last = OSMParts.RawValue.bitWidth - 1 - held.rawValue.leadingZeroBitCount
        }
        return true
    }

    /// Nil where a blob without objects is met: it may be in any place.
    mutating func parts() throws -> [OSMParts]? {
        guard let ways = try first(with: [.ways, .relations], from: 0),
            let relations = try first(with: .relations, from: ways)
        else { return nil }
        guard Self.areInOrder(seen.sorted { $0.key < $1.key }.map(\.value)) else { throw PBFError.unsorted }
        return blobs.indices.map { seen[$0] ?? ($0 < ways ? .nodes : $0 < relations ? .ways : .relations) }
    }

    /// The number of the blobs where there is none.
    private mutating func first(with wanted: OSMParts, from start: Int) throws -> Int? {
        var low = start, high = blobs.count
        while low < high {
            let middle = (low + high) / 2, held = try parts(of: middle)
            guard !held.isEmpty else { return nil }
            if held.isDisjoint(with: wanted) { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private mutating func parts(of blob: Int) throws -> OSMParts {
        if let known = seen[blob] { return known }
        try inflated.inflate(blobs[blob])
        var sink = PartsOnly()
        let held = try inflated.withBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
        seen[blob] = held
        return held
    }
}
