struct CoverageReport {
    let tiles: [TileBox]
    /// Around the map. Over 180 deg its west edge is east of its east edge.
    let frame: BBox
    let sampled: Int
    let holes: [(lat: Double, lon: Double)]
}
