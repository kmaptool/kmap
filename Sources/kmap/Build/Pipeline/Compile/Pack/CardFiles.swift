import Foundation

struct CardFiles: BuildStep {
    private static let fatFileLimit: Int64 = 4_294_967_295

    let context: BuildContext
    let launcher: MkgmapLauncher
    let pack: PackOptions
    let buildRoot: URL

    func write(_ tiles: [CompiledTile], report: ProgressReport) async throws -> [URL] {
        // The index comes on top of the tiles.
        var headroom = 0.85
        while true {
            let groups = groups(of: tiles, upTo: Int64(Double(Self.fatFileLimit) * headroom))
            let files = groups.map { file(of: $0.name) }
            let oversized = try await writeGroups(groups, of: tiles, report: report).joined(separator: ", ")
            if oversized.isEmpty { return files }
            var fixedCount = false
            if case .count = recipe.splitMode { fixedCount = true }
            guard headroom > 0.5, !fixedCount else {
                log.warn(
                    "\(oversized) exceed(s) FAT32's 4 GB — the file(s) will not copy onto a card;"
                        + " use --parts or --split=fit to cut smaller"
                )
                return files
            }
            headroom -= 0.15
            log.warn("\(oversized) came out past FAT32's limit — packing again with more room for the index")
            // The next attempt may name its files otherwise, and these hold gigabytes.
            for file in files { FileTools.removeIfPresent(file.deletingLastPathComponent()) }
        }
    }

    private func file(of name: String) -> URL {
        buildRoot.appendingPathComponent(name, isDirectory: true).appendingPathComponent("gmapsupp.img")
    }

    private func groups(of tiles: [CompiledTile], upTo limit: Int64) -> [PackedGroup] {
        TilePacker(
            mode: recipe.splitMode,
            axis: SplitAxis.best(for: recipe.coverage),
            slug: recipe.areaSlug,
            regions: recipe.regions,
            countryOf: recipe.countryOf
        )
        .groups(tiles.map { PackedTile(id: $0.tile.mapID, bbox: $0.tile.bbox, bytes: $0.size) }, upTo: limit)
    }

    /// - Returns: the names of those past FAT32's limit.
    private func writeGroups(
        _ groups: [PackedGroup],
        of tiles: [CompiledTile],
        report: ProgressReport
    ) async throws -> [String] {
        let members = groups.map { $0.members.map { tiles[$0] } }
        let course = ProgressCourse(weights: members.map { Double($0.reduce(Int64(0)) { $0 + $1.size }) })
        var oversized: [String] = []
        for (index, group) in groups.enumerated() {
            try Task.checkCancellation()
            let size = try await writeCard(members[index], named: group.name, report: report.part(index, of: course))
            if size > Self.fatFileLimit { oversized.append(group.name) }
        }
        return oversized
    }

    private func writeCard(_ group: [CompiledTile], named name: String, report: ProgressReport) async throws -> Int64 {
        let produced = file(of: name), outDir = produced.deletingLastPathComponent()
        FileTools.removeIfPresent(outDir)
        Folders.ensure(outDir)

        // With the overview, so the far zooms read 1 small map, not every tile.
        let tileDir = group.first?.url.deletingLastPathComponent() ?? buildRoot.appendingPathComponent("tiles")
        let overview = tileDir.appendingPathComponent("\(recipe.overviewMapID).img")
        let inputs = group.map(\.url) + (try overviewIfAny(overview))

        let arguments = pack.arguments(
            mode: "--gmapsupp",
            areaName: name,
            outputDir: outDir,
            inputs: inputs
        )

        let course = OutputPart.course(indexing: recipe.searchIndex)
        log.step("writing \(name) — \(group.count) tile(s)")
        board.detail(.compile, t("%@: writing", name))
        try await PackRun(context: context, launcher: launcher).run(
            arguments,
            in: outDir,
            inputs: pack.inputs(addingTypTo: inputs),
            growing: { FileTools.size(of: produced) },
            towards: group.reduce(Int64(0)) { $0 + $1.size },
            takingIn: report.part(.takeIn, of: course),
            writing: report.part(.write, of: course)
        )

        guard FileTools.exists(produced) else { throw BuildError.noOutput(name) }
        guard ImgContainer.isWhole(produced) else { throw BuildError.cutShort(name) }
        let size = FileTools.size(of: produced)
        log.ok("\(name): \(Fmt.bytes(size))")
        return size
    }

    private func overviewIfAny(_ overview: URL) throws -> [URL] {
        guard FileTools.exists(overview) else { return [] }
        guard ImgContainer.isWhole(overview) else { throw BuildError.cutShort(overview.lastPathComponent) }
        return [overview]
    }
}
