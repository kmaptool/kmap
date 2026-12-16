import Foundation

/// Writes a repaired copy of an extract.
struct PBFRewriter {
    let url: URL
    let plan: RepairPlan
    let network: RoadNetwork
    let language: String
    var barriers: [Int64: String] = [:]
    var ferrataEnds: Set<Int64> = []
    /// Areas with the venue of another one.
    var repeatedVenues: Set<Int64> = []
    var labels = LabelRules()
    /// In the order of their ids.
    var contours: [URL] = []
    /// True ends the rewrite. The cancellation of a task is not seen on other threads.
    var shouldStop: @Sendable () -> Bool = { false }
    var progress = ProgressReport.silent

    /// By the id of the way. The planner numbers the points of a way without those missing in the
    /// extract.
    private var inserts: [Int64: [WayInsert]] {
        var inserts: [Int64: [WayInsert]] = [:]
        for (way, planned) in plan.inserts {
            let refs = network.refs[network.points(of: Int(way))]
            inserts[network.wayID[Int(way)]] = planned.map { insert in
                let at = refs.startIndex + Int(insert.segment)
                return WayInsert(
                    anchor: refs[at],
                    occurrence: refs[..<at].filter { $0 == refs[at] }.count,
                    along: insert.along,
                    node: insert.node
                )
            }
        }
        return inserts
    }

    private var tables: RewriteTables {
        RewriteTables(
            moves: plan.moves,
            merges: plan.merges,
            inserts: inserts,
            barriers: barriers,
            ferrataEnds: ferrataEnds,
            repeatedVenues: repeatedVenues
        )
    }

    func write(to destination: URL) throws -> RewriteTally {
        let rebuilder = BlockRebuilder(tables: tables, labels: labels)
        try RewriteTrouble.refuseOverwriting(url, contours, with: destination)
        var output = RewriteOutput(
            writer: try PBFWriter(to: destination),
            additions: RepairAdditions(plan: plan, language: language),
            contours: contours
        )
        var batch = RewriteBatch(width: Machine.readers)
        try Data(contentsOf: url, options: .alwaysMapped).withUnsafeBytes { file in
            try PBFBlobs.forEach(in: file) { header, kind, blob in
                batch.add((header, blob, kind == PBFSchema.dataBlob))
                guard batch.isFull else { return }
                try write(&batch, with: rebuilder, into: &output)
                progress(Self.share(of: file, through: blob))
            }
            if !batch.isEmpty { try write(&batch, with: rebuilder, into: &output) }
        }
        let tally = try output.finish()
        progress(1)
        return tally
    }

    private static func share(of file: UnsafeRawBufferPointer, through blob: UnsafeRawBufferPointer) -> Double {
        guard let start = file.baseAddress, let at = blob.baseAddress, !file.isEmpty else { return 0 }
        return Double(at - start + blob.count) / Double(file.count)
    }

    private func write(
        _ batch: inout RewriteBatch,
        with rebuilder: BlockRebuilder,
        into output: inout RewriteOutput
    ) throws {
        if shouldStop() { throw CancellationError() }
        if let failure = output.failure { throw failure }
        try batch.write(with: rebuilder, into: &output)
    }
}
