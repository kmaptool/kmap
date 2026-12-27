/// The step of longitude of a source by latitude, in steps of latitude.
struct LongitudeSteps {
    /// As wide as those of latitude everywhere.
    static let even = LongitudeSteps(bands: [])
    /// Of the Copernicus DEM. It grows to the poles.
    static let copernicus = LongitudeSteps(bands: [(85, 10), (80, 5), (70, 3), (60, 2), (50, 1.5)])

    /// By the edge of a cell nearer to the equator, from the poles.
    private let bands: [(from: Int, step: Double)]

    /// Nodes from the last sample of a row to the east edge. The samples begin at the west edge.
    func linesPastTheSamples(of cell: DegreeCell) -> Int {
        let lat = cell.lat < 0 ? -cell.lat - 1 : cell.lat
        return Int((bands.first { lat >= $0.from }?.step ?? 1).rounded(.up))
    }
}
