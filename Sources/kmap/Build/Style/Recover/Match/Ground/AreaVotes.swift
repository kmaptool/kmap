/// The areas of a sort that were on the map when it was made, and those edited since. A point tells of the
/// map whenever its area was edited, while the area of a missing one may be newer than the map.
struct AreaVotes: Equatable {
    var before = AreaCount()
    var later = AreaCount()

    /// What the areas tell of the map.
    var told: AreaCount { count(by: basis) }

    var basis: AreaBasis {
        let all = count(by: .all), points = count(by: .points)
        // The few that nobody has touched are no fair share.
        if before.isTelling { return before.isAbsent && !all.isAbsent ? .all : .before }
        let isStray = Double(all.pointed) < DeriveThresholds.stray * Double(all.areas)
        return points.isTelling && !points.isAbsent && !isStray ? .points : .before
    }

    static func + (one: AreaVotes, other: AreaVotes) -> AreaVotes {
        AreaVotes(before: one.before + other.before, later: one.later + other.later)
    }

    func count(by basis: AreaBasis) -> AreaCount {
        switch basis {
        case .before: before
        case .all: before + later
        case .points: before + AreaCount(areas: later.pointed, pointed: later.pointed)
        }
    }
}
