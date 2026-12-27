/// How much of the objects on the ground the map draws.
struct GroundCount {
    private typealias Votes = (present: Sighting, absent: Sighting)

    /// Of whole objects.
    private var whole: Votes = (Sighting(), Sighting())
    /// Of the pieces of the edges of areas. How much ground is behind 1, and on which side, is not known.
    private var pieces: Votes = (Sighting(), Sighting())
    /// Identified by 1 number of theirs: close up, and only further out.
    private(set) var near = Sighting()
    private(set) var far = Sighting()

    /// Their places are drawn close up, by whatever number, or a point stands inside them.
    var present: Sighting { told.present }

    var absent: Sighting { told.absent }

    /// What is identified is there too, though none of its places is only its own.
    var drawnCount: Int { max(present.count, near.count) }

    var isTelling: Bool { drawnCount + absent.count >= PortThresholds.fewestToPort }

    var isNowhere: Bool { absent.count >= PortThresholds.fewestToPort && isUnseen }

    var isUnseen: Bool { drawnCount == 0 && far.count == 0 }

    /// Whether most of them are drawn at no zoom.
    var isMostlyNowhere: Bool {
        absent.count >= PortThresholds.fewestToPort && absent.count > drawnCount + far.count
    }

    /// Whether fewer of them are there close up than not, and less of their length or ground.
    var isMostlyMissing: Bool {
        absent.count >= PortThresholds.fewestToPort && absent.count > present.count
            && absent.extent >= present.extent
    }

    /// The pieces tell only where too few objects are whole.
    private var told: Votes {
        guard whole.present.count + whole.absent.count < PortThresholds.fewestToPort else { return whole }
        var all = whole
        all.present.add(pieces.present)
        all.absent.add(pieces.absent)
        return all
    }

    static func + (one: GroundCount, other: GroundCount) -> GroundCount {
        var sum = one
        sum.whole.present.add(other.whole.present)
        sum.whole.absent.add(other.whole.absent)
        sum.pieces.present.add(other.pieces.present)
        sum.pieces.absent.add(other.pieces.absent)
        sum.near.add(other.near)
        sum.far.add(other.far)
        return sum
    }

    static func += (one: inout GroundCount, other: GroundCount) { one = one + other }

    mutating func add(_ seen: Sighting, isDrawn: Bool, isPiece: Bool = false) {
        switch (isDrawn, isPiece) {
        case (true, false): whole.present.add(seen)
        case (false, false): whole.absent.add(seen)
        case (true, true): pieces.present.add(seen)
        case (false, true): pieces.absent.add(seen)
        }
    }

    /// - Parameter isClose: nil for a point inside an area, which the census does not look for.
    mutating func see(_ seen: Sighting, isClose: Bool?) {
        switch isClose {
        case true?: near.add(seen)
        case false?: far.add(seen)
        case nil: whole.present.add(seen)
        }
    }

    func isLeftOut(_ kind: MapElementKind) -> Bool {
        isMissingCloseUp(kind) && !isDrawnFurtherOut(kind)
    }

    func isDrawnOnlyFurtherOut(_ kind: MapElementKind) -> Bool {
        isMissingCloseUp(kind) && isDrawnFurtherOut(kind)
    }

    func isDrawn(_ kind: MapElementKind) -> Bool {
        drawnCount >= PortThresholds.fewestToPort && isMostlyPresent(kind)
    }

    private func isMissingCloseUp(_ kind: MapElementKind) -> Bool {
        absent.count >= PortThresholds.fewestToPort && !isMostlyPresent(kind)
    }

    private func isDrawnFurtherOut(_ kind: MapElementKind) -> Bool {
        let isStray =
            far.count < PortThresholds.fewestToPort
            || Double(far.count) < DeriveThresholds.drawnShare * Double(absent.count)
        return !isStray && far.weight(kind) > near.weight(kind)
    }

    private func isMostlyPresent(_ kind: MapElementKind) -> Bool {
        Sighting(count: drawnCount, extent: present.extent).isMost(beside: absent, kind)
    }
}
