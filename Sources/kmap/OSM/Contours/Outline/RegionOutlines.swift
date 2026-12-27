/// The outlines of the regions of a build, requested side by side and once. The first answer
/// counts, also a missing outline: all the steps of a build cut by the same ground.
final class RegionOutlines: Sendable {
    private let regions: [Region]
    private let log: Log
    private let answer = Locked<Task<[RegionOutline?], Never>?>(nil)

    init(of regions: [Region], log: Log) {
        self.regions = regions
        self.log = log
    }

    /// By the order of the regions.
    func all() async -> [RegionOutline?] {
        while true {
            let asked = answer.withLock { answer in
                let asked = answer ?? Task { await self.ask() }
                answer = asked
                return asked
            }
            let outlines = await withTaskCancellationHandler {
                await asked.value
            } onCancel: {
                asked.cancel()
            }
            guard asked.isCancelled, !Task.isCancelled else { return outlines }
            // Another step was stopped, and this one was not.
            answer.withLock { if $0 == asked { $0 = nil } }
        }
    }

    private func ask() async -> [RegionOutline?] {
        let found = Locked([RegionOutline?](repeating: nil, count: regions.count))
        let failure = Locked<Error?>(nil)
        try? await TaskLanes.run(regions.count, atOnce: regions.count) { [regions] index in
            do {
                let outline = try await RegionOutline.of(regions[index])
                found.withLock { $0[index] = outline }
            } catch {
                failure.withLock { $0 = $0 ?? error }
            }
        }
        if !Task.isCancelled, let error = failure.withLock({ $0 }) {
            log.warn("region outlines not downloaded: \(ErrorWords.of(error))")
        }
        return found.withLock { $0 }
    }
}
