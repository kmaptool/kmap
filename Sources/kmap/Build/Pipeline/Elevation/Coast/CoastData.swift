import Foundation

/// The coastline data that the sea of the map is drawn from. It tells open sea from land that an
/// elevation source leaves out.
struct CoastData {
    /// Windows takes 32 kB of arguments.
    private static let filesPerRun = 200

    var pack = DataPack.sea
    let runner: ProcessRunner
    /// Made, and removed at the end.
    let folder: URL
    let log: (String) -> Void

    /// Those with no land in them. Nil without the data, or where it does not read.
    func openSea(among cells: Set<DegreeCell>) async throws -> Set<DegreeCell>? {
        guard !cells.isEmpty else { return [] }
        guard pack.isInstalled, let unpacker = Archive.current else { return nil }
        Paths.ensure(folder)
        defer { FileTools.removeIfPresent(folder) }
        do {
            try await unpack([CoastIndex.fileName], by: unpacker)
            guard let file = unpacked()[CoastIndex.fileName] else { throw CocoaError(.fileNoSuchFile) }
            let text = try Gzip.contents(of: Data(contentsOf: file))
            let index = CoastIndex(text, over: cells)
            let shores = cells.reduce(into: [DegreeCell: [String]]()) { $0[$1] = index.shores(of: $1) }
            try await unpack(Set(shores.values.joined()).sorted(), by: unpacker)
            let land = try land(in: unpacked().filter { $0.key != CoastIndex.fileName })
            return try Set(shores.filter { try !hasLand($0.key, in: $0.value, of: land) }.keys)
        } catch {
            // Or a stop, which ends the unpacker too, reads as damage.
            try Task.checkCancellation()
            log("\(pack.file.lastPathComponent): \(ErrorWords.of(error))")
            return nil
        }
    }

    private func unpack(_ names: [String], by unpacker: Archive) async throws {
        for start in stride(from: 0, to: names.count, by: Self.filesPerRun) {
            let some = names[start..<min(start + Self.filesPerRun, names.count)]
            let unpack = unpacker.unpack(
                pack.target,
                into: folder,
                matching: some.map { "*" + Archive.pattern(of: $0) }
            )
            // A file that did not come is missed below.
            _ = try await runner.run(unpack.executable, unpack.arguments, allowFailure: true) { _ in }
        }
    }

    private func unpacked() -> [String: URL] {
        Dictionary(FileTools.allFiles(under: folder).map { ($0.lastPathComponent, $0) }) { first, _ in first }
    }

    private func land(in files: [String: URL]) throws -> [String: [OutlineRing]] {
        try files.mapValues { file in
            try Task.checkCancellation()
            return try CoastLand.rings(in: file)
        }
    }

    private func hasLand(
        _ cell: DegreeCell,
        in shores: [String],
        of land: [String: [OutlineRing]]
    ) throws -> Bool {
        let box = BBox(
            minLon: Double(cell.lon),
            minLat: Double(cell.lat),
            maxLon: Double(cell.lon + 1),
            maxLat: Double(cell.lat + 1)
        )
        return try shores.contains { name in
            guard let rings = land[name] else { throw CocoaError(.fileNoSuchFile) }
            return rings.contains { $0.touches(box) }
        }
    }
}
