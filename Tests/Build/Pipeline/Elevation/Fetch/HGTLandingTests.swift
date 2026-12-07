import XCTest

@testable import kmap

final class HGTLandingTests: ReliefTestCase {
    func testACellAnotherKmapConvertedMeanwhileIsKept() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1"))
        Paths.ensure(copernicus.tifCacheDirectory)
        defer { FileTools.removeIfPresent(copernicus.tifCacheDirectory) }
        let hgt = copernicus.cachedTile(lat: 44, lon: 34)
        Paths.ensure(hgt.deletingLastPathComponent())
        try FileTools.write(Data("theirs".utf8), to: hgt)
        let mosaic = HGTConversion.Mosaic { lat, lon in
            let file = copernicus.downloadedTif(lat: lat, lon: lon)
            return FileTools.exists(file) ? file : nil
        }

        XCTAssertNoThrow(
            try HGTLanding(log: Log()).land((lat: 44, lon: 34), from: mosaic, to: hgt, nodes: copernicus.nodes)
        )
        XCTAssertEqual(try Data(contentsOf: hgt), Data("theirs".utf8))
    }

    func testHalfMadeElevationCellsGoAfterAnHour() throws {
        let cache = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("kmap-hgt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cache) }
        for name in ["N45E006.hgt", "N45E006.hgt.1a2b3c4d.part", "N45E007.hgt.5e6f7a8b.part", "notes.part"] {
            try Data().write(to: cache.appendingPathComponent(name))
        }
        let old = Date().addingTimeInterval(-7200)
        for name in ["N45E006.hgt", "N45E006.hgt.1a2b3c4d.part", "notes.part"] {
            try FileManager.default.setAttributes(
                [.modificationDate: old],
                ofItemAtPath: cache.appendingPathComponent(name).path
            )
        }
        HGTLanding.removeAbandonedParts(in: cache)
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: cache.path)),
            ["N45E006.hgt", "N45E007.hgt.5e6f7a8b.part", "notes.part"]
        )
    }
}
