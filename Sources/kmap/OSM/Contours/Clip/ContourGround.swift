/// The ground that has contours, as cells.
protocol ContourGround {
    /// Degrees of a cell.
    var cell: Double { get }

    func keeps(lat: Double, lon: Double) -> Bool
}
