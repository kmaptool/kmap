import Foundation

/// GEDTM30 (OpenGeoHub): bare earth at 1 arc-second, 65S to 85N. CC BY 4.0.
///
/// 1 BigTIFF of 432 GB, read by ranges. The pixels are centred on whole arc-seconds, so a node is a
/// pixel. The values are metres, though the metadata has a scale of 0.1.
struct GEDTM30: DEMSource {
    static let v12 = GEDTM30(
        url: URL(
            string: "https://s3.opengeohub.org/global/dtm/v1.2/"
                + "gedtm_rf_m_30m_s_20060101_20151231_go_epsg.4326.3855_v1.2.tif"
        )!
    )

    let sourceID = "gedtm1"
    let directoryName = "GED1"
    let label = "GEDTM30"
    let credits = ["GEDTM30: OpenGeoHub, CC BY 4.0"]
    let url: URL
    let file: RemoteFile
    let grid = HGTGrid.oneArcSecond
    let edition: String

    init(url: URL, edition: String = "v1.2") {
        self.url = url
        self.edition = edition
        file = RemoteFile(url)
    }

    var kind: DEMSourceKind { .gedtm(self) }
    var chunks: GEDTM30Chunks { GEDTM30Chunks() }
    var marks: GEDTM30Marks { GEDTM30Marks(directory: cacheDirectory, edition: edition) }

    func isSea(_ cell: DegreeCell) -> Bool { FileTools.exists(marks.sea(cell)) }

    /// Whether the cell is converted or known to have nothing.
    func isDone(_ cell: DegreeCell) -> Bool {
        has(cell) || marks.has(cell)
    }
}
