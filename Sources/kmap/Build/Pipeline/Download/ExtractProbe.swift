import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The reason of a missing answer is kept, so that a region is not probed again.
struct ExtractProbe: Sendable {
    var source: ExtractSource?
    var refused: String?
    /// Whether the server did not answer at all.
    private var isSilent = false

    init(source: ExtractSource? = nil, refused: String? = nil) {
        self.source = source
        self.refused = refused
    }

    private init(failure: Error) {
        self.init(refused: ErrorWords.of(failure))
        isSilent = !DownloadError.isAnswer(failure) && NetworkFault.isPassing(failure)
    }

    static func ask(_ url: URL, server: ServerRecord) async -> ExtractProbe {
        let probe = await answer(of: url, server: server)
        if probe.isSilent { server.wasSilent(url) }
        return probe
    }

    private static func answer(of url: URL, server: ServerRecord) async -> ExtractProbe {
        do {
            return ExtractProbe(source: try await ExtractLocator.locate(url, noting: server))
        } catch {
            return ExtractProbe(failure: error)
        }
    }

    /// Not returned through the group: see `ExtractWave`.
    static func ask(_ regions: [Region], server: ServerRecord) async throws -> [ExtractProbe] {
        let answers = Locked([ExtractProbe](repeating: ExtractProbe(), count: regions.count))
        try await TaskLanes.run(regions.count, atOnce: regions.count) { index in
            guard let url = regions[index].pbfURL else { return }
            let probe = await answer(of: url, server: server)
            answers.withLock { $0[index] = probe }
        }
        let probes = answers.withLock { $0 }
        // After all of them: an answer to 1 is an answer of the server.
        for (region, probe) in zip(regions, probes) where probe.isSilent { region.pbfURL.map(server.wasSilent) }
        return probes
    }
}
