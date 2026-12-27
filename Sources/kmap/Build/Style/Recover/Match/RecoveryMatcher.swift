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
    private let covered: CoveredGround
    private let census: GroundCensus?
    private let made: Int64?
    /// 1 byte per element, shared by every extract: the best match any managed. A raw buffer:
    /// cores write disjoint ranges at once.
    private let matches: UnsafeMutableBufferPointer<UInt8>
    private let coarseAnswered: UnsafeMutableBufferPointer<Bool>
    private var evidence = Evidence()
    /// Guesses by place, kept until every extract is matched exactly.
    private var rescues: [RescuedPoint] = []
    private var rescued: Set<Int> = []
    private var countedWays = Set<Int64>()
    private var countedNodes = Set<Int64>()
    private(set) var groundTags: [String: Int] = [:]
    private(set) var ground: GroundCensus.Counts = [:]
    private(set) var areaPoints = AreaPoints()

    init(
        dump: ElementDump,
        coarse: ElementDump,
        frame: BBox,
        several: Bool,
        numbers: ObjectNumbers? = nil,
        made: Int64? = nil,
        stop: StopFlag = StopFlag(),
        log: Log,
        progress: RecoverProgress?
    ) {
        self.dump = dump
        self.coarse = coarse
        self.frame = frame
        self.several = several
        self.stop = stop
        self.made = made
        let covered = CoveredGround(dump)
        self.covered = covered
        census = numbers.map { GroundCensus(dump, $0, covered: covered, made: made) }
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
        // Meanings of what is on the ground of the map, over every core, counted in order: an object
        // counted in an earlier extract is not counted again.
        var ways = Lanes.map(index.ways.count) { [covered] at in
            index.ways[at].cells.contains(where: covered.holds) ? TagMeaning.of(index.ways[at].tags) : nil
        }
        for (at, way) in index.ways.enumerated() where several && !countedWays.insert(way.id).inserted {
            ways[at] = nil
        }
        var nodes = Lanes.map(index.nodes.count) { [covered] at in
            covered.holds(index.nodes[at].cell) ? TagMeaning.of(index.nodes[at].tags) : nil
        }
        for (at, node) in index.nodes.enumerated() where several && !countedNodes.insert(node.id).inserted {
            nodes[at] = nil
        }
        for tag in ways.lazy.compactMap({ $0 }) { groundTags[tag, default: 0] += 1 }
        for tag in nodes.lazy.compactMap({ $0 }) { groundTags[tag, default: 0] += 1 }
        progress?.move(to: .matching(extract.lastPathComponent))
        progress?.count(0, of: dump.count)
        let found = try await ExactMatch.evidence(dump, against: index, matches: matches, progress: progress)
        let counts = census?.counts(index, ways: ways, nodes: nodes, filledHoles: found.filledHoles, stop: stop)
        for (kind, counts) in counts ?? [:] {
            ground[kind, default: [:]].merge(counts, uniquingKeysWith: +)
        }
        evidence.merge(found)
        countAreaPoints(index, meanings: ways, nodes: nodes)
        // A stage of its own, or the bar would sit at 100% meanwhile.
        progress?.move(to: .placing(extract.lastPathComponent))
        await CoarseMatcher.match(coarse, index: index, answered: coarseAnswered, into: &evidence)
        try Task.checkCancellation()
        // A point an earlier extract placed is not looked up again: `PointRescue.settle` keeps the
        // first guess.
        let placed = await PointRescue.find(
            dump,
            matches: matches,
            index: index,
            skipping: rescued,
            progress: progress
        )
        try Task.checkCancellation()
        rescued.formUnion(placed.map(\.at))
        rescues += placed
    }

    func finish() -> Evidence {
        PointRescue.settle(rescues, matches: matches, into: &evidence)
        // The kinds whose nodes are drawn. An extract read later may have more.
        areaPoints.drawn = Set(
            (ground[.point] ?? [:]).reduce(into: [String: GroundCount]()) {
                $0[$1.key.tag, default: GroundCount()] += $1.value
            }
            .filter { !$0.value.isUnseen }.keys
        )
        evidence.tally(dump, coarse: coarse, matches: UnsafeBufferPointer(matches))
        return evidence
    }

    /// After the exact match, which finds the points of nodes.
    private func countAreaPoints(_ index: GroundIndex, meanings: [String?], nodes: [String?]) {
        let points = (0..<dump.count).filter {
            dump.elements[$0].kind == .point && matches[$0] == EvidenceMatch.unmatched.rawValue
        }
        areaPoints += AreaPoints.count(
            index,
            meanings: meanings,
            points: points.compactMap { at in dump.chain(at).first.map { ($0, dump.elements[at].type) } },
            nodes: nodes,
            made: made,
            stop: stop
        )
    }
}
