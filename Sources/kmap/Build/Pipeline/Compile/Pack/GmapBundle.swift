import Foundation

/// The BaseCamp folder: the card's tiles in the desktop layout.
struct GmapBundle: BuildStep {
    private static let depth = 12

    let context: BuildContext
    let launcher: MkgmapLauncher
    let pack: PackOptions
    let demCells: [URL]
    let buildRoot: URL

    var directory: URL { buildRoot.appendingPathComponent("gmap", isDirectory: true) }

    /// Inside a `.gmapi` wrapper in some releases. The shallowest found.
    static func folder(in outDir: URL) -> URL? {
        // Hidden ones too: a map may be named ".5 ...".
        func folders(in dir: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter(FileTools.isDirectory).sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        var level = folders(in: outDir)
        for _ in 0..<Self.depth where !level.isEmpty {
            if let found = level.first(where: { $0.pathExtension.lowercased() == "gmap" }) { return found }
            level = level.flatMap(folders(in:))
        }
        return nil
    }

    /// A folder has no FAT32 limit, so tiles are never grouped. The compiled overview is left out:
    /// mkgmap builds another and would list this one as a tile.
    func write(_ tiles: [CompiledTile], report: ProgressReport) async throws -> URL {
        let outDir = directory
        FileTools.removeIfPresent(outDir)
        Paths.ensure(outDir)

        let arguments = pack.arguments(
            mode: "--gmapi",
            areaName: recipe.areaSlug,
            outputDir: outDir,
            options: options(tiles: tiles.map(\.tile.bbox)),
            inputs: tiles.map(\.url)
        )

        log.step("writing the BaseCamp folder — \(tiles.count) tile(s)")
        board.detail(.compile, t("%@: writing", "gmap"))
        try await PackRun(context: context, launcher: launcher).run(
            arguments,
            in: outDir,
            inputs: pack.inputs(addingTypTo: tiles.map(\.url)),
            growing: { FileTools.treeSize(of: outDir) },
            towards: tiles.reduce(Int64(0)) { $0 + $1.size },
            takingIn: .silent,
            writing: report
        )

        guard let bundle = Self.folder(in: outDir) else { throw BuildError.noGmap }
        log.ok("gmap: \(Fmt.bytes(FileTools.treeSize(of: bundle)))")
        return bundle
    }

    /// For BaseCamp's profile and the overview's relief: the tiles carry theirs.
    func options(tiles: [BBox]) -> [String] {
        var options = [
            "--overview-mapname=\(recipe.overviewMapID)",
            "--overview-mapnumber=\(recipe.overviewMapID)",
            "--show-profiles=1"
        ]
        if !demCells.isEmpty {
            options.append(DEMOptions.cells(demCells, runIn: directory))
            options.append("--overview-dem-dist=\(DEMOptions.overviewDistance)")
        }
        if toolchain.mkgmapIsPatched {
            options += MapOptions.overviewWrap(tiles: tiles)
        }
        return options
    }
}
