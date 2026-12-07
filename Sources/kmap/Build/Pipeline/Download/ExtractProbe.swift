import Foundation

/// The reason of a silence is kept, so a region is not asked again.
struct ExtractProbe: Sendable {
    var source: ExtractSource?
    var refused: String?

    static func ask(_ url: URL) async -> ExtractProbe {
        do {
            return ExtractProbe(source: try await ExtractLocator.locate(url))
        } catch {
            return ExtractProbe(refused: ErrorWords.of(error))
        }
    }

    /// Not returned through the group: see `ExtractLocator.newestAnswering`.
    static func ask(_ regions: [Region]) async -> [ExtractProbe] {
        let answers = Locked([ExtractProbe](repeating: ExtractProbe(), count: regions.count))
        await withTaskGroup(of: Void.self) { group in
            for (index, region) in regions.enumerated() {
                guard let url = region.pbfURL else { continue }
                group.addTask {
                    let answer = await ask(url)
                    answers.withLock { $0[index] = answer }
                }
            }
        }
        return answers.withLock { $0 }
    }
}
