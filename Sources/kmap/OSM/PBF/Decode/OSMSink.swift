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
    /// For every group, wanted or not.
    mutating func sawGroup(_ part: OSMParts)
    mutating func begin(_ block: OSMBlock)
    mutating func end(_ block: OSMBlock)
}

extension OSMSink {
    var wantedParts: OSMParts { .all }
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
