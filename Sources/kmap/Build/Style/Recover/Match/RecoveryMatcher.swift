import Foundation

/// Matches the map's elements against the ground, extract by extract: exact first, then by place.
final class RecoveryMatcher {
    let dump: ElementDump
    /// The zoomed-out drawings: a reserve's hatch may exist only there.
    let coarse: ElementDump
    let frame: BBox
    let log: Log
    let progress: RecoverProgress?
    /// With several extracts, an object in 2 of them counts once.
    let several: Bool
    let stop: StopFlag
    /// 1 byte per element, shared by every extract: the best match any managed. A raw buffer:
    /// cores write disjoint ranges at once.
    private let matches: UnsafeMutableBufferPointer<UInt8>
    private let coarseAnswered: UnsafeMutableBufferPointer<Bool>
    private var evidence = Evidence()
    /// Guesses by place, kept until every extract has had its exact say.
    private var rescues: [RescuedPoint] = []
    private var rescued: Set<Int> = []
    private var countedWays = Set<Int64>()
    private var countedNodes = Set<Int64>()
    private(set) var groundTags: [String: Int] = [:]

    init(
        dump: ElementDump,
        coarse: ElementDump,
        frame: BBox,
        several: Bool,
        stop: StopFlag = StopFlag(),
        log: Log,
        progress: RecoverProgress?
    ) {
        self.dump = dump
        self.coarse = coarse
        self.frame = frame
        self.several = several
        self.stop = stop
        self.log = log
        self.progress = progress
        matches = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: dump.count)
        matches.initialize(repeating: EvidenceMatch.unmatched.rawValue)
        coarseAnswered = UnsafeMutableBufferPointer<Bool>.allocate(capacity: coarse.count)
        coarseAnswered.initialize(repeating: false)
    }

    deinit {
        matches.deallocate()
        coarseAnswered.deallocate()
    }

    func read(_ extract: URL) async throws {
        try Task.checkCancellation()
        log.step("matching against \(extract.lastPathComponent)")
        progress?.move(to: .indexing(extract.lastPathComponent))
        let index: GroundIndex
        do {
            index = try GroundIndex(extract: extract, frame: frame, stop: stop)
        } catch let error as PBFError {
            throw RecoveryTrouble.unreadableExtract(extract, error)
        }
        log.append("\(index.ways.count) tagged way(s), \(index.nodes.count) tagged node(s) in frame")
        // Meanings over every core, counted in order: an object counted in an earlier extract is
        // not counted again.
        let wayMeanings = Lanes.map(index.ways.count) { TagMeaning.of(index.ways[$0].tags) }
        for (at, way) in index.ways.enumerated() where !several || countedWays.insert(way.id).inserted {
            if let tag = wayMeanings[at] { groundTags[tag, default: 0] += 1 }
        }
        let nodeMeanings = Lanes.map(index.nodes.count) { TagMeaning.of(index.nodes[$0].tags) }
        for (at, node) in index.nodes.enumerated() where !several || countedNodes.insert(node.id).inserted {
            if let tag = nodeMeanings[at] { groundTags[tag, default: 0] += 1 }
        }
        progress?.move(to: .matching(extract.lastPathComponent))
        progress?.count(0, of: dump.count)
        evidence.merge(
            try await ExactMatch.evidence(
                dump,
                against: index,
                matches: matches,
                progress: progress
            )
        )
        // A stage of its own, or the bar would sit at 100% meanwhile.
        progress?.move(to: .placing(extract.lastPathComponent))
        await CoarseMatcher.match(coarse, index: index, answered: coarseAnswered, into: &evidence)
        try Task.checkCancellation()
        // A point an earlier extract placed is not looked up again: `PointRescue.settle` keeps the
        // first guess.
        let found = await PointRescue.find(
            dump,
            matches: matches,
            index: index,
            skipping: rescued,
            progress: progress
        )
        try Task.checkCancellation()
        rescued.formUnion(found.map(\.at))
        rescues += found
    }

    func finish() -> Evidence {
        PointRescue.settle(rescues, matches: matches, into: &evidence)
        evidence.tally(dump, matches: UnsafeBufferPointer(matches))
        return evidence
    }
}
