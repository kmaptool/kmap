import XCTest

@testable import kmap

class GroundTestCase: XCTestCase {
    var directory = URL(fileURLWithPath: "/tmp")

    func index() throws -> RegionIndex {
        let out = RegionIndex()
        try out.parse(listing())
        return out
    }

    /// As from the server.
    func listing() -> Data {
        func feature(_ id: String, _ parent: String?, box: [Double]) -> String {
            let parentLine = parent.map { "\"parent\": \"\($0)\"," } ?? ""
            return """
                {"properties": {"id": "\(id)", "name": "\(id)", \(parentLine)
                  "urls": {"pbf": "https://example.org/\(id).osm.pbf"}},
                 "geometry": {"coordinates": [[[\(box[0]), \(box[1])], [\(box[2]), \(box[1])],
                                               [\(box[2]), \(box[3])], [\(box[0]), \(box[3])]]]}}
                """
        }
        // 2 rings either side of the 180th meridian: the box around them spans the globe.
        let antimeridian = """
            {"properties": {"id": "antimeridian", "name": "antimeridian",
              "urls": {"pbf": "https://example.org/antimeridian.osm.pbf"}},
             "geometry": {"coordinates": [
                [[[-180, 51], [-130, 51], [-130, 71], [-180, 71]]],
                [[[172, 51], [180, 51], [180, 71], [172, 71]]]]}}
            """
        let json = """
            {"features": [
              \(feature("continent", nil, box: [19, 41, 180, 82])),
              \(feature("coastal", "continent", box: [32, 44, 37, 46.5])),
              \(feature("exclave", "continent", box: [19.41, 54.32, 22.89, 55.39])),
              \(feature("inland", "continent", box: [27, 56, 36, 62])),
              \(feature("south", "continent", box: [36, 43, 50, 51])),
              \(feature("neighbour", nil, box: [23.3, 57.5, 26.9, 59.7])),
              \(feature("district", "continent", box: [60, 50, 80, 60])),
              \(feature("enclave", "district", box: [61, 51, 62, 52])),
              \(antimeridian)
            ]}
            """
        return Data(json.utf8)
    }

    func box(_ b: [Double]) -> BBox { BBox(minLon: b[0], minLat: b[1], maxLon: b[2], maxLat: b[3]) }

    /// A map drawn evenly over the rectangles, each spot weighed by its area. The tiles are the
    /// rectangles by default.
    func drawn(_ boxes: [[Double]], tiles: [[Double]]? = nil) -> DrawnGround {
        DrawnGround(
            spots: boxes.map { .init(box: box($0), weight: box($0).squareDegrees) },
            tiles: (tiles ?? boxes).map(box)
        )
    }

    func read(_ ground: DrawnGround) throws -> [String] {
        GroundChoice(drawn: ground, index: try index()).toRead().map(\.region.id)
    }

    func cache(_ id: String, readable: Bool = true) throws {
        let extract = CachedExtracts.destination(for: try XCTUnwrap(index().region(id)))
        addTeardownBlock { FileTools.removeIfPresent(extract) }
        Folders.ensure(extract.deletingLastPathComponent())
        guard readable else { return try FileTools.write(Data([1, 2, 3]), to: extract) }
        let writer = try PBFWriter(to: extract)
        writer.header()
        try writer.finish()
    }

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-drawn-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func map(_ files: [(String, String, [UInt8])]) throws -> URL {
        try ImgFixture.container(files, into: directory)
    }

    func assertBox(
        _ box: BBox,
        _ expected: [Double],
        accuracy: Double = 1e-4,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for (got, want) in zip([box.minLon, box.minLat, box.maxLon, box.maxLat], expected) {
            XCTAssertEqual(got, want, accuracy: accuracy, "\(box)", file: file, line: line)
        }
    }
}
