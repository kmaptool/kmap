import Foundation

struct LowSpaceWarning: BuildStep {
    private static let lowSpace: Int64 = 8_000_000_000

    let context: BuildContext

    func run() {
        // Once per volume: on macOS each answer is a round trip to a system service.
        var asked: Set<String> = []
        // Each may be a link to another disk.
        let caches = [Paths.pbfCache, Paths.hgtCache].map(FileTools.resolvingLinks)
        for folder in ([workDirectory, Paths.root, recipe.outputFolder.url] + caches).map(
            PathResolution.nearestPresent
        ) {
            if let volume = Volume.id(of: folder), !asked.insert(volume).inserted { continue }
            guard let free = Volume.freeSpace(at: folder), free < Self.lowSpace else { continue }
            let shown = PathText.display(folder)
            log.warn("only \(Fmt.bytes(free)) free on the volume holding \(shown) — large regions may not fit")
        }
    }
}
