import Foundation

/// The tiles of an archive, moved into the cache.
struct ViewfinderUnpack {
    /// The names of those it has, also of another size.
    let tiles: [String]
    /// The exit code of an unpacker that did not finish.
    let stopCode: Int32?

    init(
        _ archive: URL,
        for source: ViewfinderDEM,
        with unpacker: Archive,
        runner: ProcessRunner,
        log: (String) -> Void
    ) async throws {
        let folder = ViewfinderStaging.unpackFolder(in: source.cacheDirectory)
        try Folders.make(folder)
        defer { FileTools.removeIfPresent(folder) }
        func trouble(unpacking names: [String] = []) async throws -> Int32? {
            let unpack = unpacker.unpack(archive, into: folder, matching: names)
            let ran = try await runner.run(unpack.executable, unpack.arguments, allowFailure: true) { _ in }
            if unpacker.hasUnpacked(ran.exitCode) { return nil }
            if unpacker.isDiskFull(ran.exitCode) { throw CocoaError(.fileWriteOutOfSpace) }
            try Self.checkRoom(in: folder, for: source.grid)
            return ran.exitCode
        }
        stopCode = try await trouble()
        if stopCode != nil {
            // Any of them may have failed its check. Their names in the archive are their paths
            // here.
            for (name, file) in Self.entries(of: folder) where Self.isTile(file) {
                if try await trouble(unpacking: [Archive.pattern(of: name)]) != nil { FileTools.removeIfPresent(file) }
            }
        }
        tiles = try Self.land(folder, for: source, log: log)
    }

    /// A tile of another size stays, and so does one in the cache. A failed move is an error once
    /// the others are moved.
    /// - Returns: the names of the tiles.
    static func land(_ folder: URL, for source: ViewfinderDEM, log: (String) -> Void) throws -> [String] {
        var names = Set<String>()
        var trouble: Error?
        for file in FolderListing.allFiles(under: folder) where isTile(file) {
            let cell = DegreeCell(name: file.deletingPathExtension().lastPathComponent)
            if let cell { names.insert(cell.name) }
            guard let cell, source.grid.isWhole(file) else {
                log("\(file.lastPathComponent) in the archive is not a \(source.sourceID) tile — left out")
                continue
            }
            if !source.has(cell) {
                let tile = source.cachedTile(cell)
                FileTools.removeIfPresent(tile)
                do {
                    try FileTools.move(file, to: tile)
                } catch  where !source.has(cell) {
                    trouble = error
                    continue
                } catch {
                    // Another kmap was first.
                }
            }
        }
        if let trouble { throw trouble }
        return names.sorted()
    }

    /// Of an archive unpacked there. The path of an entry has a `/` on any system.
    private static func entries(of folder: URL, at path: String = "") -> [(name: String, file: URL)] {
        FolderListing.contents(of: folder).flatMap { file -> [(name: String, file: URL)] in
            let name = path + file.lastPathComponent
            return FileTools.isDirectoryItself(file) ? entries(of: file, at: name + "/") : [(name, file)]
        }
    }

    private static func isTile(_ file: URL) -> Bool { file.pathExtension.lowercased() == "hgt" }

    /// Throws where the disk has no room for 1 more tile: tar gives no reason for its stop.
    private static func checkRoom(in folder: URL, for grid: HGTGrid) throws {
        let trial = folder.appendingPathComponent("room")
        defer { FileTools.removeIfPresent(trial) }
        do {
            try FileTools.fill(trial, with: Data(count: grid.bytes))
        } catch  where OutOfSpace.isCause(of: error) {
            throw error
        } catch {
            // Any other failure is left to the unpacker.
        }
    }
}
