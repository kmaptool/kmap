/// How many areas there are of a sort, and how many of them have a point inside.
struct AreaCount: Equatable {
    var areas = 0
    var pointed = 0

    var isTelling: Bool { areas >= PortThresholds.fewestToPort }

    /// Whether most of them have none.
    var isAbsent: Bool { isTelling && pointed * 2 < areas }

    static func + (one: AreaCount, other: AreaCount) -> AreaCount {
        AreaCount(areas: one.areas + other.areas, pointed: one.pointed + other.pointed)
    }

    static func - (one: AreaCount, other: AreaCount) -> AreaCount {
        AreaCount(areas: one.areas - other.areas, pointed: one.pointed - other.pointed)
    }
}
