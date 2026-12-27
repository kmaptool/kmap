import Foundation

/// Writes a repaired copy of an extract.
struct PBFRewriter {
    let url: URL
    let plan: RepairPlan
    let language: String
    var barriers: [Int64: BarrierWayKind] = [:]
    var ferrataEnds: Set<Int64> = []
    /// The areas with the venue of another place.
    var venues = VenueKeepers()
    var labels = LabelRules()
    /// In the order of their ids.
    var contours: [URL] = []
    /// True ends the rewrite. The cancellation of a task is not seen on other threads.
    var shouldStop: @Sendable () -> Bool = { false }
    var progress = ProgressReport.silent

    private var tables: RewriteTables {
        RewriteTables(
            moves: plan.moves,
            merges: plan.merges,
            routeOutlines: plan.routeOutlines,
            inserts: plan.wayInserts,
            barriers: barriers,
            ferrataEnds: ferrataEnds,
            repeatedVenues: venues.repeated,
            venueContacts: venues.contacts
        )
    }

    func write(to destination: URL) throws -> RewriteTally {
        let rebuilder = BlockRebuilder(tables: tables, labels: labels)
        try RewriteTrouble.refuseOverwriting(url, contours, with: destination)
        var output = RewriteOutput(
            writer: try PBFWriter(to: destination),
            additions: RepairAdditions(plan: plan, language: language),
            contours: contours,
            shouldStop: shouldStop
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
        try output.check()
        try batch.write(with: rebuilder, into: &output)
    }
}
