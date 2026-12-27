import Foundation

/// The tags are left as numbers, as few objects are changed.
struct RewriteBlock: OSMSink {
    private(set) var nodes = NodeRun()
    private(set) var ways = WayRun()
    /// Read where they may change, or beside other objects.
    private(set) var relations = RelationRun()
    /// True even where they are not read.
    private(set) var hasRelations = false
    /// By the index in the strings.
    private var traits: [StringTraits] = []
    private var hasTraits = false

    private let labels: LabelRules
    private let readsRelations: Bool
    /// The index of an empty string, for those outside the table.
    private var empty: Int32 = 0

    init(_ bytes: UnsafeRawBufferPointer, buffers: inout DecodeBuffers, for rebuilder: BlockRebuilder) throws {
        let labels = rebuilder.labels
        try self.init(bytes, &buffers, labels, readsRelations: rebuilder.mayChangeRelations)
        // A mixed block may be written in parts.
        if isMixed, !readsRelations { try self.init(bytes, &buffers, labels, readsRelations: true) }
    }

    private init(
        _ bytes: UnsafeRawBufferPointer,
        _ buffers: inout DecodeBuffers,
        _ labels: LabelRules,
        readsRelations: Bool
    ) throws {
        self.labels = labels
        self.readsRelations = readsRelations
        try BlockDecoder.decode(bytes, into: &self, buffers: &buffers)
    }

    var wantedParts: OSMParts { readsRelations ? .all : [.nodes, .ways] }

    var hasNodes: Bool { !nodes.rows.isEmpty }
    var hasWays: Bool { !ways.rows.isEmpty }
    /// The usual tools write no such blocks.
    var isMixed: Bool { [hasNodes, hasWays, hasRelations].filter { $0 }.count > 1 }

    mutating func begin(_ block: OSMBlock) {
        let strings = block.strings.all() + [""]
        empty = Int32(strings.count - 1)
        nodes.strings = strings
        ways.strings = strings
        relations.strings = strings
        guard !labels.isEmpty else { return }
        traits = labels.traits(of: strings)
        hasTraits = traits.contains { !$0.isEmpty }
    }

    mutating func sawGroup(_ part: OSMParts) {
        if part == .relations { hasRelations = true }
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        for tag in tags { nodes.tags.append(index(tag)) }
        nodes.append(id, lat, lon)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        for (key, value) in zip(keys, values) {
            ways.tags.append(index(key))
            ways.tags.append(index(value))
        }
        ways.append(id, refs)
    }

    mutating func relation(
        id: Int64,
        memberKinds kinds: ArraySlice<Int32>,
        memberIDs ids: ArraySlice<Int64>,
        memberRoles roles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        for (key, value) in zip(keys, values) {
            relations.tags.append(index(key))
            relations.tags.append(index(value))
        }
        // A damaged block may have fewer roles.
        var role = roles.startIndex
        for (kind, ref) in zip(kinds, ids) {
            relations.members.append(
                MemberRow(kind: kind, role: role < roles.endIndex ? index(roles[role]) : empty, ref: ref)
            )
            role += 1
        }
        relations.append(id)
    }

    @inline(__always)
    func traits<Run: ElementRun>(of run: Run, at: Int) -> StringTraits {
        guard hasTraits else { return [] }
        var found: StringTraits = []
        for tag in run.tagRange(at: at) { found.formUnion(traits[Int(run.tags[tag])]) }
        return found
    }

    private func index(_ string: Int32) -> Int32 {
        UInt32(bitPattern: string) < UInt32(bitPattern: empty) ? string : empty
    }
}
