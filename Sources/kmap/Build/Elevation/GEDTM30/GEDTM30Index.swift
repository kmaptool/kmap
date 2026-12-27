import Foundation

/// Where the tiles are in the file.
struct GEDTM30Index: Sendable {
    /// Entries this near are read together: a round trip costs more than the entries between.
    static let nearby = 64
    /// Past this the index is damaged.
    private static let largestTile = 64 << 20
    private static let lanes = 6

    let layout: GEDTM30Layout
    private let file: any ByteSource
    private let order: TIFFOrder

    init(_ file: any ByteSource) async throws {
        (layout, order) = try await Self.reading(file) {
            let tags = try await GEDTM30Tags(file)
            return (try await GEDTM30Layout(tags), tags.order)
        }
        self.file = file
    }

    /// The tiles in order, cut where 2 neighbours are not nearby.
    static func runs(of tiles: Set<Int>) -> [[Int]] {
        var runs: [[Int]] = []
        for tile in tiles.sorted() {
            if let last = runs.last?.last, tile - last <= nearby {
                runs[runs.count - 1].append(tile)
            } else {
                runs.append([tile])
            }
        }
        return runs
    }

    func spans(of tiles: Set<Int>) async throws -> [Int: GEDTM30Span] {
        let runs = Self.runs(of: tiles.filter { (0..<layout.tileCount).contains($0) })
        let spans = Locked<[Int: GEDTM30Span]>([:])
        try await Self.reading(file) {
            try await TaskLanes.run(runs.count, atOnce: Self.lanes) { index in
                let found = try await self.spans(ofRun: runs[index])
                spans.withLock { $0.merge(found) { kept, _ in kept } }
            }
        }
        return spans.withLock { $0 }
    }

    /// Any failure drops the ranges kept: a damaged header may send the next read past the end.
    private static func reading<T>(_ file: any ByteSource, _ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch {
            file.forget()
            throw error
        }
    }

    private func spans(ofRun run: [Int]) async throws -> [Int: GEDTM30Span] {
        let first = run[0], length = run[run.count - 1] - first + 1
        async let offsets = entries(layout.tileOffsets, from: first, length)
        async let sizes = entries(layout.tileSizes, from: first, length)
        let (places, counts) = try await (offsets, sizes)
        var spans: [Int: GEDTM30Span] = [:]
        for tile in run {
            let offset = Int64(places[tile - first]), count = counts[tile - first]
            guard GEDTM30Layout.offsets.contains(offset), (0...Self.largestTile).contains(count) else {
                throw GEDTM30Trouble.notTIFF
            }
            spans[tile] = GEDTM30Span(offset: offset, count: count)
        }
        return spans
    }

    private func entries(_ column: GEDTM30Column, from first: Int, _ length: Int) async throws -> [Int] {
        let size = column.entrySize
        let data = try await file.bytes(at: column.offset + Int64(first * size), count: length * size)
        guard data.count == length * size else { throw GEDTM30Trouble.truncated }
        return (0..<length).map { order.int(data, $0 * size, size) }
    }
}
