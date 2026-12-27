import Foundation

/// The Copernicus DEM, from its public buckets.
struct CopernicusDEM: DEMTileSource {
    /// 1 arc-second.
    static let glo30 = CopernicusDEM(
        sourceID: "copernicus1",
        directoryName: "COP1",
        grid: .oneArcSecond,
        bucket: "copernicus-dem-30m",
        resolutionField: "10",
        tifCacheName: "copernicus-tif",
        label: "Copernicus GLO-30"
    )

    /// 3 arc-seconds.
    static let glo90 = CopernicusDEM(
        sourceID: "copernicus3",
        directoryName: "COP3",
        grid: .threeArcSeconds,
        bucket: "copernicus-dem-90m",
        resolutionField: "30",
        tifCacheName: "copernicus3-tif",
        label: "Copernicus GLO-90"
    )

    static let credit = "Copernicus DEM: (c) DLR 2010-2014, Airbus 2014-2018, ESA"

    let sourceID: String
    let directoryName: String
    let grid: HGTGrid
    let bucket: String
    /// In the names of the objects.
    let resolutionField: String
    let tifCacheName: String
    let label: String
    let family = "Copernicus"
    let credits = [Self.credit]
    let longitudeSteps = LongitudeSteps.copernicus

    var tileListURL: URL? { URL(string: "https://\(bucket).s3.amazonaws.com/tileList.txt") }
    var tileListCacheName: String { "\(bucket)-tiles.txt" }

    func tileURL(_ cell: DegreeCell) -> URL? {
        let name = cell.name
        let stem = "Copernicus_DSM_COG_\(resolutionField)_\(name.prefix(3))_00_\(name.suffix(4))_00_DEM"
        return URL(string: "https://\(bucket).s3.amazonaws.com/\(stem)/\(stem).tif")
    }

    /// Every line has its end.
    func isWholeTileList(_ data: Data) -> Bool { data.last == UInt8(ascii: "\n") }

    /// A stem a line: `Copernicus_DSM_COG_10_N44_00_E034_00_DEM`.
    func parseTileList(_ text: String) -> Set<DegreeCell> {
        // The lines end in CRLF, which is 1 character and not equal to "\n".
        let cells = text.split(whereSeparator: \.isNewline).compactMap { line -> DegreeCell? in
            let fields = line.split(separator: "_")
            return fields.count >= 7 ? DegreeCell(name: String(fields[4] + fields[6])) : nil
        }
        return Set(cells)
    }
}
