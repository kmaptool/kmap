/// Where an end lands on a segment, between 2 joints next to each other.
struct RepairLanding {
    let place: (lat: Double, lon: Double)
    /// Metres from the end.
    let distance: Double
    /// Along the segment as mapped, 0 to 1.
    let along: Double
    let joints: (RepairJoint, RepairJoint)
    /// The joint in this very place.
    let joint: RepairJoint?

    /// The nearer joint, where it is in 1 place with the landing.
    /// - Parameter kx: metres in a degree of longitude.
    func jointInPlace(_ kx: Double) -> RepairJoint? {
        func metres(_ joint: RepairJoint) -> Double {
            GroundMetres.distance(place.lat, place.lon, joint.place.lat, joint.place.lon, kx)
        }
        let nearer = metres(joints.0) <= metres(joints.1) ? joints.0 : joints.1
        return metres(nearer) <= RepairGap.touching ? nearer : nil
    }
}
