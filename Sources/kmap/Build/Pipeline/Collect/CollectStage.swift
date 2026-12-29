import Foundation

struct CollectStage: BuildStep {
    let context: BuildContext
    let work: WorkFolder

    func run(_ map: CompiledMap) throws -> [BuildOutput] {
        board.set(.collect, .running, t("copying"))
        // One may have been too young when the build began.
        AbandonedOutputs(folder: recipe.outputDirectory).sweep()
        let (folder, lock) = claimedDestination()
        defer { withExtendedLifetime(lock) {} }
        Folders.ensure(folder)
        defer { if Folders.isEmpty(folder) { FileTools.removeIfPresent(folder) } }
        let written = try OutputPlacement(context: context).place(outputs(of: map, in: folder))
        guard !written.isEmpty else { throw BuildError.noOutput(recipe.areaSlug) }
        if map.gmap != nil {
            log.append(
                "BaseCamp tells maps apart by family id: another kmap map installed with id"
                    + " \(recipe.familyID) replaces this one there"
            )
        }
        if recipe.customPOIs { CustomPOIs(context: context).write(to: folder) }
        // A record that fails does not undo the maps.
        do {
            let manifest = BuildManifest(recipe: recipe, outputs: written)
            try FileTools.write(manifest.text, to: folder.appendingPathComponent(BuildManifest.name))
        } catch {
            log.warn("\(BuildManifest.name) could not be written: \(ErrorWords.of(error))")
        }
        work.cleanUp()
        board.set(.collect, .done, tn("%d file(s)", written.count))
        return written
    }

    private func outputs(of map: CompiledMap, in folder: URL) -> [(source: URL, destination: URL)] {
        let cards = map.cards.enumerated().map { index, card in
            (card, folder.appendingPathComponent(recipe.names.file(ordinal: index + 1, of: map.cards.count)))
        }
        return cards
            + [map.gmap].compactMap { $0 }.map {
                ($0, folder.appendingPathComponent(recipe.names.gmap, isDirectory: true))
            }
    }

    /// A numbered folder's lock may be another build's.
    private func claimedDestination() -> (folder: URL, lock: HeldLock?) {
        var lock: HeldLock?
        let output = recipe.outputFolder
        let folder = output.free { candidate in
            guard OutputFolder.isFree(candidate) else { return false }
            guard candidate != output.url else { return true }
            lock = HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: candidate))
            return lock != nil
        }
        return (folder, lock)
    }
}
