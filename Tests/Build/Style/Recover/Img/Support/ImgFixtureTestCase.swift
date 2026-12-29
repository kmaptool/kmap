import XCTest

@testable import kmap

class ImgFixtureTestCase: XCTestCase {
    /// 2 subdivisions 2 degrees apart: 3 points in the west one, 1 of them 1000 units east of its
    /// middle, and 3 of another code in the east one.
    static let detail: [FixtureSubdivision] = [
        .init(
            lon: 10.5,
            lat: 50.5,
            halfLon: 0.2,
            halfLat: 0.2,
            points: [.init(type: 0x2a), .init(type: 0x2a, dLon: 1000), .init(type: 0x2b, dLon: -1000)]
        ),
        .init(
            lon: 12.5,
            lat: 50.5,
            halfLon: 0.2,
            halfLat: 0.2,
            points: [.init(type: 0x64), .init(type: 0x64, dLat: 500), .init(type: 0x64, dLat: -500)]
        )
    ]

    var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-census-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func map(rgn: Bool = true) throws -> URL {
        let tre = TreFixture.tre(bounds: BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51), detail: Self.detail)
        var files = [("63000001", "TRE", tre)]
        if rgn { files.append(("63000001", "RGN", TreFixture.rgn(detail: Self.detail))) }
        return try ImgFixture.container(files, into: directory)
    }

    func slot(_ type: Int) -> Int { Evidence.slot(.point, type) }

    func region(_ rings: [[(lon: Double, lat: Double)]]) -> Region {
        let boxes = rings.map { ring -> BBox in
            var box = BBox.empty
            for vertex in ring { box.extend(lon: vertex.lon, lat: vertex.lat) }
            return box
        }
        var all = BBox.empty
        for box in boxes {
            all.extend(lon: box.minLon, lat: box.minLat)
            all.extend(lon: box.maxLon, lat: box.maxLat)
        }
        return Region(
            id: "r",
            name: "r",
            parentID: nil,
            pbfURL: nil,
            bbox: all,
            boxes: boxes,
            rings: rings.map(RegionRing.init)
        )
    }

    func census(off grounds: [BBox]) throws -> [SubdivisionTally] {
        try census(off: grounds.map { ImgGround($0) })
    }

    func census(off grounds: [ImgGround]) throws -> [SubdivisionTally] {
        try OffGroundCensus(img: try map(), grounds: grounds, stop: StopFlag()).tallies().sorted {
            $0.box.minLon < $1.box.minLon
        }
    }
}
