/// A segment of a way, after the changes planned before.
struct RepairSegment {
    /// From the first node to the last. At least 2.
    let joints: [RepairJoint]

    /// - Parameter first: the number of its first point in the network.
    init(of way: Int32, from first: Int, in network: RoadNetwork, after plan: RepairPlan) {
        func mapped(_ point: Int, along: Double) -> RepairJoint {
            let ref = plan.standing(network.refs[point])
            let place = plan.moves[ref].map { ($0.lat, $0.lon) } ?? (network.lat[point], network.lon[point])
            return RepairJoint(ref: ref, place: place, along: along)
        }
        let offset = Int32(first - network.points(of: Int(way)).lowerBound)
        let between = (plan.inserts[way] ?? []).compactMap { insert -> RepairJoint? in
            guard insert.segment == offset, case .at(let along) = insert.place else { return nil }
            return RepairJoint(ref: plan.standing(insert.node), place: insert.at, along: along)
        }
        joints =
            [mapped(first, along: 0)] + between.sorted { $0.along < $1.along } + [mapped(first + 1, along: 1)]
    }

    var ends: (RepairJoint, RepairJoint) { (joints[0], joints[joints.count - 1]) }

    /// Where the line passes through another: at a node put into 1 of them, or between the joints.
    /// - Parameter kx: metres in a degree of longitude.
    func crossing(of other: RepairSegment, _ kx: Double) -> (lat: Double, lon: Double)? {
        for (line, beside) in [(self, other), (other, self)] {
            for joint in line.joints.dropFirst().dropLast()
            where beside.landing(from: joint.place, kx).distance <= RepairGap.touching {
                return joint.place
            }
        }
        for (a, b) in zip(joints, joints.dropFirst()) {
            for (c, d) in zip(other.joints, other.joints.dropFirst()) {
                if let place = SegmentCrossing.place(a.place, b.place, c.place, d.place) { return place }
            }
        }
        return nil
    }

    /// The nearest place of the line through the joints.
    /// - Parameter kx: metres in a degree of longitude.
    func landing(from place: (lat: Double, lon: Double), _ kx: Double) -> RepairLanding {
        var nearest = Self.landing(from: place, between: joints[0], joints[1], kx)
        for (a, b) in zip(joints.dropFirst(), joints.dropFirst(2)) {
            let landing = Self.landing(from: place, between: a, b, kx)
            if landing.distance < nearest.distance { nearest = landing }
        }
        return nearest
    }

    private static func landing(
        from place: (lat: Double, lon: Double),
        between a: RepairJoint,
        _ b: RepairJoint,
        _ kx: Double
    ) -> RepairLanding {
        let (distance, along) = GroundMetres.project(
            place.lat,
            place.lon,
            a.place.lat,
            a.place.lon,
            b.place.lat,
            b.place.lon,
            kx
        )
        return RepairLanding(
            place: (
                a.place.lat + along * (b.place.lat - a.place.lat), a.place.lon + along * (b.place.lon - a.place.lon)
            ),
            distance: distance,
            along: a.along + along * (b.along - a.along),
            joints: (a, b),
            joint: along <= 0 ? a : along >= 1 ? b : nil
        )
    }
}
