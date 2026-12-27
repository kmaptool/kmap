import Foundation

/// Adds the nodes before the first way and the ways before the first relation, as the format orders
/// them.
struct RewriteOutput {
    private let writer: PBFWriter
    private let additions: RepairAdditions
    private let shouldStop: @Sendable () -> Bool
    private var contours: ContourBlobs
    private var tally = RewriteTally()
    private var hasAddedNodes = false
    private var hasAddedWays = false

    init(
        writer: PBFWriter,
        additions: RepairAdditions,
        contours: [URL],
        shouldStop: @escaping @Sendable () -> Bool = { false }
    ) {
        self.writer = writer
        self.additions = additions
        self.shouldStop = shouldStop
        self.contours = ContourBlobs(files: contours)
    }

    /// Throws once the rewrite is stopped or the file cannot be written.
    func check() throws {
        if shouldStop() { throw CancellationError() }
        if let failure = writer.writeFailure { throw failure }
    }

    mutating func copy(header: UnsafeRawBufferPointer, blob: UnsafeRawBufferPointer) {
        writer.copy(header: header, blob: blob)
        tally.copied += 1
    }

    mutating func write(
        _ rebuilt: RebuiltBlock?,
        of block: RewriteBlock,
        header: UnsafeRawBufferPointer,
        blob: UnsafeRawBufferPointer
    ) throws {
        let rebuilt = rebuilt ?? (isSplit(block) ? RebuiltBlock(block) : nil)
        if let rebuilt {
            writer.nodes(runs: [(rebuilt.nodes, 0..<rebuilt.nodes.count)])
            tally.rebuilt += 1
            tally += rebuilt.tally
        }
        if block.hasWays || block.hasRelations, !hasAddedNodes { try addNodes() }
        if let rebuilt { writer.ways(runs: [(rebuilt.ways, 0..<rebuilt.ways.count)]) }
        if block.hasRelations, !hasAddedWays { try addWays() }
        if let rebuilt { writer.relations(rebuilt.relations) } else { copy(header: header, blob: blob) }
    }

    mutating func finish() throws -> RewriteTally {
        if !hasAddedNodes { try addNodes() }
        if !hasAddedWays { try addWays() }
        try writer.finish()
        return tally
    }

    private func isSplit(_ block: RewriteBlock) -> Bool {
        block.isMixed && !(hasAddedNodes && hasAddedWays) && !(additions.isEmpty && contours.files.isEmpty)
    }

    /// The ids of the repair start at 2^40, of the contours at 2^42, and are to ascend for the
    /// split.
    private mutating func addNodes() throws {
        hasAddedNodes = true
        let nodes = additions.nodes
        writer.nodes(nodes)
        tally.addedNodes = nodes.count
        tally.contourBlocks += try contours.copy(.nodes, into: writer, check: check)
    }

    private mutating func addWays() throws {
        hasAddedWays = true
        let ways = additions.ways
        writer.ways(ways)
        tally.addedWays = ways.count
        tally.contourBlocks += try contours.copy(.ways, into: writer, check: check)
    }
}
