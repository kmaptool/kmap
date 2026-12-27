/// Where the samples are on the ground, in degrees.
struct GeoTIFFPlacement {
    private static let widestStep = 10.0

    /// Of sample (0, 0).
    let originLon: Double
    let originLat: Double
    /// The latitude step is negative: rows run southwards.
    let stepLon: Double
    let stepLat: Double

    init(_ tags: GeoTIFFTags) throws {
        let scale = tags.numbers(.modelPixelScale), tie = tags.numbers(.modelTiepoint)
        guard scale.count >= 2, tie.count >= 6 else { throw GeoTIFFTrouble.unsupported("no geo-referencing") }
        // The sample of an area is its centre.
        let isArea = TIFFRasterType(geoKeys: tags.numbers(.geoKeyDirectory)) == .area
        let lon = tie[3] - tie[0] * scale[0] + (isArea ? scale[0] / 2 : 0)
        let lat = tie[4] + tie[1] * scale[1] - (isArea ? scale[1] / 2 : 0)
        guard lon.isFinite, lat.isFinite, abs(lon) <= 360, abs(lat) <= 180,
            scale[0] > 0, scale[0] <= Self.widestStep, scale[1] > 0, scale[1] <= Self.widestStep
        else {
            throw GeoTIFFTrouble.unsupported("geo-referencing off the globe")
        }
        originLon = lon
        originLat = lat
        stepLon = scale[0]
        stepLat = -scale[1]
    }
}
