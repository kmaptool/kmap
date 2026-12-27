import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The reason of a missing answer is kept, so that a region is not probed again.
struct ExtractProbe: Sendable {
    var source: ExtractSource?
    var refused: String?

    static func ask(_ url: URL, server: ServerRecord) async -> ExtractProbe {
        do {
            let source = try await ExtractLocator.locate(url)
            server.answerCame(from: source.url)
            return ExtractProbe(source: source)
        } catch {
            return ExtractProbe(refused: ErrorWords.of(error))
        }
    }

    /// Not returned through the group: see `ExtractLocator.newestAnswering`.
    static func ask(_ regions: [Region], server: ServerRecord) async throws -> [ExtractProbe] {
        let answers = Locked([ExtractProbe](repeating: ExtractProbe(), count: regions.count))
        try await TaskLanes.run(regions.count, atOnce: regions.count) { index in
            guard let url = regions[index].pbfURL else { return }
            let answer = await ask(url, server: server)
            answers.withLock { $0[index] = answer }
        }
        return answers.withLock { $0 }
    }
}
