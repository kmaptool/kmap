import Foundation

/// FABDEM v1.2 (University of Bristol): Copernicus GLO-30 without forests and buildings, 60S to
/// 80N. CC BY-NC-SA 4.0. From the mirror at Hugging Face.
struct FABDEM: DEMTileSource {
    static let v12 = FABDEM()

    private static let root = "https://huggingface.co/buckets/links-ads/fabdem/resolve"
    private static let suffix = "_FABDEM_V1-2"
    /// Degrees a side of a folder.
    private static let folderSide = 10

    let sourceID = "fabdem1"
    let directoryName = "FAB1"
    let grid = HGTGrid.oneArcSecond
    let tifCacheName = "fabdem-tif"
    let label = "FABDEM"
    let family = "FABDEM"
    /// Resampled from the steps of Copernicus.
    let longitudeSteps = LongitudeSteps.even
    /// The licence requires the Copernicus credit too.
    let credits = ["FABDEM: University of Bristol, CC BY-NC-SA 4.0", CopernicusDEM.credit]
    let tileListURL = URL(string: "\(Self.root)/FABDEM_v1-2_tiles.geojson")
    let tileListCacheName = "fabdem-tiles.geojson"

    /// By its corners: `N40E040-N50E050`.
    static func folder(of cell: DegreeCell) -> String {
        func corner(_ degrees: Int) -> Int { Int((Double(degrees) / Double(folderSide)).rounded(.down)) * folderSide }
        let southWest = DegreeCell(lat: corner(cell.lat), lon: corner(cell.lon))
        return southWest.name + "-" + southWest.offset(north: folderSide, east: folderSide).name
    }

    func tileURL(_ cell: DegreeCell) -> URL? {
        URL(
            string: "\(Self.root)/tiles/\(Self.folder(of: cell))\(Self.suffix)/\(cell.name)\(Self.suffix).tif"
        )
    }

    /// GeoJSON.
    func isWholeTileList(_ data: Data) -> Bool { (try? JSONSerialization.jsonObject(with: data)) != nil }

    /// From the file names in the GeoJSON. Those with a padded latitude, `N079W106`, are of the
    /// same tiles.
    func parseTileList(_ text: String) -> Set<DegreeCell> {
        var cells = Set<DegreeCell>()
        let suffix = Array("\(Self.suffix).tif".utf8), length = DegreeCell.nameLength
        var text = text
        // Foundation's search copies the rest of the string for each match on Linux.
        text.withUTF8 { bytes in
            var at = length
            while at + suffix.count <= bytes.count {
                guard bytes[at] == suffix[0], bytes[at..<(at + suffix.count)].elementsEqual(suffix) else {
                    at += 1
                    continue
                }
                let name = String(decoding: bytes[(at - length)..<at], as: UTF8.self)
                if let cell = DegreeCell(name: name) { cells.insert(cell) }
                at += suffix.count
            }
        }
        return cells
    }
}
