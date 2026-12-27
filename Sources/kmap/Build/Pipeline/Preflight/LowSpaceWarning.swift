import Foundation

struct LowSpaceWarning: BuildStep {
    private static let lowSpace: Int64 = 8_000_000_000

    let context: BuildContext

    func run() {
        // Once per volume: on macOS each answer is a round trip to a system service.
        var asked: Set<String> = []
        // Each may be a link to another disk.
        let caches = [Paths.pbfCache, Paths.hgtCache].map(FileTools.resolvingLinks)
        for folder in ([workDirectory, Paths.root, recipe.destinationDirectory] + caches).map(
            PathResolution.nearestPresent
        ) {
            if let volume = FileTools.volume(of: folder), !asked.insert(volume).inserted { continue }
            guard let free = FileTools.freeSpaceBytes(at: folder), free < Self.lowSpace else { continue }
            log.warn(
                "only \(Fmt.bytes(free)) free on the volume holding \(Paths.display(folder)) — large regions may not fit"
            )
        }
    }
}
