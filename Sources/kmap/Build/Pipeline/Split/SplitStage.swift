import Foundation

struct SplitStage: BuildStep {
    let context: BuildContext
    let annotate: AnnotateStep

    /// - Parameter annotated: kept for the next round, which only cuts finer.
    func run(_ extracts: [URL], cut: TileCut, annotated: inout [String]?) async throws -> TileSet {
        board.set(.split, .running, annotated == nil ? t("reading the extract") : t("starting"))
        let scope = annotate.scope
        let annotates = annotated == nil && scope.title(foldsContours: recipe.contours) != nil
        let course = SplitPart.course(
            annotating: annotates ? AnnotatePass.seconds(repairing: scope.repairsRoads, markingVenues: true) : 0
        )
        let bar = board.report(.split)
        let folder = workDirectory.appendingPathComponent("tiles", isDirectory: true)
        FileTools.removeIfPresent(folder)
        Paths.ensure(folder)

        let files: [String]
        if let annotated {
            files = annotated
        } else {
            files = try await timings.measure(.split, "classify and repair") {
                try await annotate.run(extracts, report: bar.part(.annotate, of: course))
            }
            annotated = files
        }
        let inputs = files.map { URL(fileURLWithPath: $0) }
        let tiles = try await split(inputs, cut, into: folder, progress: bar.part(.cut, of: course)).map {
            MapTile(
                mapID: $0.mapID,
                area: $0.area,
                description: recipe.headerDescription,
                input: folder.appendingPathComponent($0.fileName)
            )
        }
        guard !tiles.isEmpty else { throw BuildError.noTiles }
        // Ids are the family and 4 digits: past 9999 a tile takes the next family's id.
        guard tiles.count <= BuildRecipe.mostTiles else { throw BuildError.tooManyTiles(tiles.count) }
        log.ok("\(tiles.count) tile(s)")
        board.set(.split, .done, tn("%d tile(s)", tiles.count))
        return TileSet(tiles: tiles, nodeCap: cut.nodes)
    }

    private func split(
        _ inputs: [URL],
        _ cut: TileCut,
        into folder: URL,
        progress: ProgressReport
    ) async throws -> [SplitTile] {
        log.step("splitting into tiles (\(inputs.count) input file(s))")
        // Either overlap shows only on a receiver.
        if toolchain.mkgmapIsPatched {
            log.step(
                "seam patch on · overlap \(recipe.shapeOverlap) units"
                    + " · land \(min(recipe.landOverlap, recipe.shapeOverlap)) units"
            )
        }
        let splitter = TileSplitter(
            options: .init(
                inputs: inputs,
                outputDirectory: folder,
                // Maps that share tile ids hide each other on a receiver.
                mapID: recipe.mapIDBase,
                maxNodes: cut.nodes,
                leastTiles: Machine.cores,
                description: recipe.headerDescription,
                areas: cut.areas,
                outlines: await outlinesAcrossTheSeam(inputs),
                // Only a patched mkgmap draws past the tile frame.
                shapeOverlap: toolchain.mkgmapIsPatched ? Int32(recipe.shapeOverlap) : 0
            ),
            progress: progress,
            // The readers' threads do not see a task's cancellation.
            shouldStop: control.stopAsked
        ) { line in
            log.output(line, stage: StageID.split.rawValue)
            board.detail(.split, line)
        }
        let tiles = try await timings.measure(.split, "cut the tiles") { try splitter.run() }
        try Task.checkCancellation()
        for tile in tiles {
            log.debug(
                "\(tile.mapID): \(tile.nodes) node(s)",
                stage: StageID.split.rawValue,
                fields: ["mapID": .string("\(tile.mapID)"), "nodes": .int(tile.nodes)]
            )
        }
        return tiles
    }

    /// Empty unless a header spans every longitude, or where an outline is missing: a partial set
    /// drops ground.
    private func outlinesAcrossTheSeam(_ inputs: [URL]) async -> [BBox] {
        let spans = inputs.contains { input in
            guard let box = (try? PBFReader(url: input).headerBBox()) ?? nil else { return false }
            return MapUnits.spansEveryLongitude(minLon: box.minLon, maxLon: box.maxLon)
        }
        guard spans else { return [] }
        var boxes: [BBox] = []
        for region in recipe.regions {
            guard let rings = await RegionOutline.rings(for: region) else {
                log.warn("no outline for \(region.name) - tiles may reach over open sea past it")
                return []
            }
            boxes += RegionOutline.boxes(of: rings)
        }
        guard !boxes.isEmpty else { return [] }
        log.append("the extract runs across 180 deg: tiles kept to the region outline")
        return boxes
    }
}
