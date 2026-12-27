import Foundation

// Needed since Swift 6.2 to name the type of a sink in the closures of other threads.
#if compiler(>=6.2)
typealias LaneSafeMetatype = SendableMetatype
#else
typealias LaneSafeMetatype = Any
#endif

/// Tags and roles are indices in the strings of the block.
protocol OSMSink: LaneSafeMetatype {
    var wantedParts: OSMParts { get }
    /// Whether `edited` is to be called.
    static var readsEdits: Bool { get }

    /// `tags` is keys and values in turn.
    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    )
    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    )
    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    )
    /// Before each node, way or relation: its last edit in seconds since 1970, nil in a file without.
    mutating func edited(_ seconds: Int64?)
    /// For every group, wanted or not.
    mutating func sawGroup(_ part: OSMParts)
    mutating func begin(_ block: OSMBlock)
    mutating func end(_ block: OSMBlock)
}

extension OSMSink {
    var wantedParts: OSMParts { .all }
    static var readsEdits: Bool { false }
    mutating func edited(_ seconds: Int64?) {}
    mutating func sawGroup(_ part: OSMParts) {}
    mutating func begin(_ block: OSMBlock) {}
    mutating func end(_ block: OSMBlock) {}

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {}
    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {}
    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {}
}
