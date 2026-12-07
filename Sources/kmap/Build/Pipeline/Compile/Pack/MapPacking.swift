import Foundation

/// Only the index and the overview are made again.
struct MapPacking: BuildStep {
    let context: BuildContext
    let launcher: MkgmapLauncher
    let pack: PackOptions
    /// Staged for the compile; the overview's relief reads them too.
    let demCells: [URL]
    let buildRoot: URL

    func run(_ tiles: [CompiledTile]) async throws -> CompiledMap {
        let total = tiles.reduce(Int64(0)) { $0 + $1.size }
        log.append("compiled \(Fmt.bytes(total)) of tiles")
        let cards = recipe.format.writesCardFiles, gmap = recipe.format.writesGmap
        let course = ProgressCourse<PackPart>([
            (.cardFiles, cards ? Double(total) : 0), (.gmap, gmap ? Double(total) : 0)
        ])
        let files = board.report(.compile).part(CompilePart.files, of: CompilePart.course)

        var map = CompiledMap()
        if cards {
            map.cards = try await CardFiles(context: context, launcher: launcher, pack: pack, buildRoot: buildRoot)
                .write(tiles, report: files.part(.cardFiles, of: course))
        }
        if gmap {
            map.gmap = try await GmapBundle(
                context: context,
                launcher: launcher,
                pack: pack,
                demCells: demCells,
                buildRoot: buildRoot
            )
            .write(tiles, report: files.part(.gmap, of: course))
        }
        return map
    }
}
