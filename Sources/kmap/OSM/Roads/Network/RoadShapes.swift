import Foundation

/// The roads, routes and obstacles of a block, or of the whole file, without their places. The
/// words of the obstacles are numbered where the blocks are joined: a common vocabulary would need
/// a lock.
struct RoadShapes: OSMSink {
    /// The number of a word is a byte.
    private static let mostWords = 255

    let wantedParts: OSMParts = .ways
    /// The ways of the outlines.
    private var members: WantedIDs

    var network = RoadNetwork()
    /// The ways with a route that are no roads. The network has them after its roads.
    private var routes = RoadNetwork()
    var obstacleRefs: [Int64] = []
    /// Of the obstacles of this block, in order.
    var words: [String] = []
    /// The nodes of the members.
    private(set) var memberRefs: [Int64: [Int64]] = [:]

    private var keys = BlockWords<RoadWayKey>()
    private var classes = BlockWords<RoadClass>()

    init(members: WantedIDs = WantedIDs(sorted: [])) { self.members = members }

    mutating func begin(_ block: OSMBlock) {
        keys = BlockWords(RoadWayTags.keys, in: block.strings)
        classes = BlockWords(RoadWayTags.classes, in: block.strings)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        guard refs.count >= RoadNetwork.leastPoints else { return }
        let tags = RoadWayTags(keys: keys, values: values, kinds: self.keys)
        if let kind = tags.roadClass(by: classes) {
            network.addWay(id, refs, level: tags.level(in: block), isPlain: kind == .small && tags.isPlain(in: block))
            if tags.isBuildingPassage(in: block) { network.passages.insert(id) }
            return
        }
        // A road stays one, whatever multipolygon it is in.
        if members.contains(id) { memberRefs[id] = Array(refs) }
        if tags.followsMerges(in: block) { addFollower(refs) }
        if tags.isRouted(in: block) { routes.addWay(id, refs, level: tags.level(in: block)) }
        guard let kind = tags.obstacle(in: block) else { return }
        words.append(tags.word(for: kind, in: block))
        addObstacle(refs, kind, height: tags.height(in: block), level: tags.level(in: block))
    }

    /// - Parameter refs: the nodes of the ways of the outline.
    mutating func add(_ outline: RoadOutline, _ refs: [Int64: [Int64]]) {
        for id in outline.members.outers {
            guard let refs = refs[id] else { continue }
            if outline.followsMerges { addFollower(refs[...]) }
            if outline.isRouted { routes.addWay(id, refs[...], level: outline.level) }
        }
        guard let kind = outline.obstacle else { return }
        for refs in outline.members.ways.compactMap({ refs[$0] }) {
            words.append(outline.word)
            addObstacle(refs[...], kind, height: outline.height, level: outline.level)
        }
    }

    mutating func absorb(_ part: RoadShapes, vocabulary: inout [String: UInt8]) throws {
        // The points of the buildings of a continent may be past 32 bits.
        guard obstacleRefs.count + part.obstacleRefs.count <= Int(Int32.max) else { throw RoadNetworkTrouble.tooLarge }
        try network.addWays(of: part.network)
        try routes.addWays(of: part.routes)

        let followerBase = network.followerRefs.count
        network.followerRefs.append(contentsOf: part.network.followerRefs)
        for start in part.network.followerStart.dropFirst() { network.followerStart.append(followerBase + start) }

        let obstacleBase = Int32(obstacleRefs.count)
        obstacleRefs.append(contentsOf: part.obstacleRefs)
        for start in part.network.obstacleStart.dropFirst() {
            network.obstacleStart.append(obstacleBase + start)
        }
        network.passages.formUnion(part.network.passages)
        network.obstacleKind.append(contentsOf: part.network.obstacleKind)
        network.obstacleHeight.append(contentsOf: part.network.obstacleHeight)
        network.obstacleLevel.append(contentsOf: part.network.obstacleLevel)
        for word in part.words { network.obstacleWord.append(number(of: word, in: &vocabulary)) }
        memberRefs.merge(part.memberRefs) { first, _ in first }
    }

    /// Once every way was read.
    mutating func addRoutes() throws {
        try network.addWays(of: routes)
        network.routeCount = routes.wayCount
        routes = RoadNetwork()
    }

    mutating func clear() {
        network = RoadNetwork()
        routes = RoadNetwork()
        obstacleRefs.removeAll(keepingCapacity: true)
        words.removeAll(keepingCapacity: true)
        memberRefs.removeAll(keepingCapacity: true)
    }

    private mutating func addFollower(_ refs: ArraySlice<Int64>) {
        network.followerRefs.append(contentsOf: refs)
        network.followerStart.append(network.followerRefs.count)
    }

    private mutating func addObstacle(_ refs: ArraySlice<Int64>, _ kind: ObstacleKind, height: Float, level: Int32) {
        network.obstacleKind.append(kind.rawValue)
        network.obstacleHeight.append(height)
        network.obstacleLevel.append(level)
        obstacleRefs.append(contentsOf: refs)
        network.obstacleStart.append(Int32(obstacleRefs.count))
    }

    private mutating func number(of word: String, in vocabulary: inout [String: UInt8]) -> UInt8 {
        if let known = vocabulary[word] { return known }
        guard network.vocabulary.count < Self.mostWords else {
            // The words past the last number are empty, "an obstacle" on a sign.
            if network.vocabulary.count == Self.mostWords { network.vocabulary.append("") }
            return UInt8(Self.mostWords)
        }
        let made = UInt8(network.vocabulary.count)
        network.vocabulary.append(word)
        vocabulary[word] = made
        return made
    }
}
