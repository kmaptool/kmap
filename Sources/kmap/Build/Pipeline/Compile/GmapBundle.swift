import Foundation

/// The BaseCamp folder: the same tiles as the card files, in the layout the desktop
/// programs read from the computer with no device attached.
extension BuildPipeline {
    /// Writes every tile into one `.gmap` folder and returns it. A folder has no FAT32
    /// limit, so the tiles are never grouped.
    ///
    /// mkgmap unpacks each tile into its subfiles, builds the overview from the `ovm_`
    /// files the compile left beside the tiles, rebuilds the index and copies the TYP in.
    /// The compiled overview is not handed over: it would be listed as one more tile.
    func writeGmap(
        _ tiles: [Weighed],
        java: JavaRuntime,
        mkgmap: URL,
        typ: URL?,
        report: ProgressReport
    ) async throws -> URL {
        let outDir = gmapDirectory
        FileTools.removeIfPresent(outDir)
        Paths.ensure(outDir)

        let arguments = combineArguments(
            java: java,
            mkgmap: mkgmap,
            mode: "--gmapi",
            areaName: recipe.areaSlug,
            outputDir: outDir,
            options: gmapOptions(tiles: tiles.map(\.tile.bbox)),
            inputs: tiles.map(\.url),
            typ: typ
        )

        log.step("writing the BaseCamp folder — \(tiles.count) tile(s)")
        detail(.compile, t("%@: writing", "gmap"))
        // Progress is the folder's growth.
        try await writingOutput(
            java,
            arguments,
            in: outDir,
            inputs: combineInputs(tiles.map(\.url), typ: typ),
            growing: { FileTools.treeSize(of: outDir) },
            towards: tiles.reduce(Int64(0)) { $0 + $1.size },
            takingIn: .silent,
            writing: report
        )

        guard let bundle = Self.gmapFolder(in: outDir) else { throw BuildError.noGmap }
        log.ok("gmap: \(Fmt.bytes(FileTools.treeSize(of: bundle)))")
        return bundle
    }

    /// Where the gmapi run writes, and runs.
    var gmapDirectory: URL {
        workDirectory.appendingPathComponent("build", isDirectory: true).appendingPathComponent(
            "gmap",
            isDirectory: true
        )
    }

    /// What the gmapi run needs beyond the identity: the overview's name and number, the
    /// flag that lets BaseCamp draw an elevation profile, and relief for the overview
    /// alone, since the tiles carry theirs already.
    func gmapOptions(tiles: [BBox] = []) -> [String] {
        var options = [
            "--overview-mapname=\(recipe.overviewMapID)",
            "--overview-mapnumber=\(recipe.overviewMapID)",
            "--show-profiles=1"
        ]
        if recipe.demLayer {
            let cells = stageDEMCells()
            if !cells.isEmpty {
                options.append(Self.demOption(cells, runIn: gmapDirectory))
                options.append("--overview-dem-dist=\(Self.overviewDEMDistance)")
            }
        }
        if toolchain.mkgmapIsPatched { options += overviewWrapOption(tiles: tiles) }
        return options
    }

    /// The `.gmap` folder mkgmap wrote under `outDir`: beside the index files today, in a
    /// `.gmapi` wrapper in other releases. The shallowest found.
    static func gmapFolder(in outDir: URL) -> URL? {
        // Hidden ones too: a map may be named ".5 ...".
        func folders(in dir: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter(FileTools.isDirectory).sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        var level = folders(in: outDir)
        for _ in 0..<Self.gmapDepth where !level.isEmpty {
            if let found = level.first(where: { $0.pathExtension.lowercased() == "gmap" }) { return found }
            level = level.flatMap(folders(in:))
        }
        return nil
    }

    /// A bound on the search, well past any wrapper.
    private static let gmapDepth = 12
}
