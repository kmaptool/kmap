import Foundation

/// Written beside the cache and moved in: existing means done, for a later build and another kmap.
struct HGTLanding: Sendable {
    private static let abandonedAfter: TimeInterval = 3600

    let log: Log

    /// Left by a killed conversion, `N45E006.hgt.<hex>.part`. A younger one may be another kmap's.
    static func removeAbandonedParts(in directory: URL) {
        let entries =
            (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for entry in entries
        where entry.pathExtension == "part" && entry.lastPathComponent.contains(".hgt.")
            && CacheClearing.isOwn(entry.lastPathComponent, in: .source) && FileTools.isRegularFile(entry)
        {
            guard let changed = FileTools.modified(of: entry), Date().timeIntervalSince(changed) > abandonedAfter else {
                continue
            }
            FileTools.removeIfPresent(entry)
        }
    }

    func land(
        _ cell: (lat: Int, lon: Int),
        from mosaic: HGTConversion.Mosaic,
        to destination: URL,
        nodes: Int
    ) throws {
        let name = HGTName.of(lat: cell.lat, lon: cell.lon)
        let directory = destination.deletingLastPathComponent()
        // Another kmap converted it meanwhile, and may have let its download go.
        guard !FileTools.exists(destination) else {
            mosaic.release(cellLat: cell.lat, cellLon: cell.lon)
            return
        }
        SweptOnce.sweep(directory) { Self.removeAbandonedParts(in: $0) }
        let making = directory.appendingPathComponent("\(name).hgt.\(UUID().uuidString.prefix(8)).part")
        defer { FileTools.removeIfPresent(making) }
        try HGTConversion.write(cell: cell, from: mosaic, to: making, nodes: nodes)
        mosaic.release(cellLat: cell.lat, cellLon: cell.lon)

        // With no neighbour in the mosaic the outer row and column came out 0.
        if let filled = (try? FixHGTEdges.repair(making, cell: cell, in: directory)) ?? nil {
            log.append("\(name).hgt: filled \(filled) edge(s)")
        }

        // mkgmap reads a short file as a wall of zeroes.
        let expected = nodes * nodes * 2
        let size = FileTools.size(of: making)
        guard size == expected else { throw HGTCutShort(size: size, expected: expected) }
        // Another kmap may have moved in the same tile meanwhile.
        do {
            try FileTools.move(making, to: destination)
        } catch {
            if !FileTools.exists(destination) { throw error }
            return
        }
        let refreshed = FixHGTEdges.refreshNeighbours(of: destination, cell: cell, in: directory)
        if !refreshed.isEmpty {
            log.append("\(name).hgt: edge shared with \(refreshed.joined(separator: ", ")) made to agree")
        }
    }
}
