import Foundation

enum ExactMatch {
    static func evidence(
        _ dump: ElementDump,
        against index: GroundIndex,
        matches: UnsafeMutableBufferPointer<UInt8>,
        progress: RecoverProgress?
    ) async throws -> Evidence {
        let cores = RecoverPace.cores
        let span = (dump.count + cores - 1) / cores
        guard span > 0 else { return Evidence() }
        // Each core's part goes to its own slot: see `ExtractLocator.newestAnswering`. Merged in
        // core order, so a sum over parts is the same every run.
        let parts = Locked([Evidence?](repeating: nil, count: cores))
        // Each core writes only its own span: nothing is shared.
        nonisolated(unsafe) let matches = matches
        try await withThrowingTaskGroup(of: Void.self) { group in
            for core in 0..<cores {
                let from = core * span
                let upTo = min(dump.count, from + span)
                guard from < upTo else { continue }
                group.addTask {
                    var mine = Evidence()
                    for at in from..<upTo {
                        if at % RecoverPace.progressStride == 0 {
                            try Task.checkCancellation()
                            progress?.advance(RecoverPace.progressStride)
                        }
                        // Matched in an earlier extract: where extracts overlap it would be
                        // counted again.
                        if matches[at] == EvidenceMatch.matched.rawValue { continue }
                        let outcome = mine.record(
                            dump.elements[at],
                            chain: dump.chain(at),
                            in: index,
                            resolution: dump.resolution(at)
                        )
                        if outcome.rawValue > matches[at] { matches[at] = outcome.rawValue }
                    }
                    let part = mine
                    parts.withLock { $0[core] = part }
                }
            }
            try await group.waitForAll()
        }
        var out = Evidence()
        for part in parts.withLock({ $0 }) { if let part { out.merge(part) } }
        return out
    }
}
