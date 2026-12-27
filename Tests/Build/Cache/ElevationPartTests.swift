import XCTest

@testable import kmap

final class ElevationPartTests: XCTestCase {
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
        ElevationPart.removeAbandoned(among: FileTools.contents(of: cache), of: .source)
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: cache.path)),
            ["N45E006.hgt", "N45E007.hgt.5e6f7a8b.part", "notes.part"]
        )
    }

    func testThePartOfAFileOfTheCacheIsOfTheCache() {
        for name in ["N45E006.hgt", HGTSeamRecord.fileName] {
            let part = ElevationPart(of: URL(fileURLWithPath: "/cache/" + name)).url.lastPathComponent
            XCTAssertEqual(ElevationPart.whole(part), name)
            XCTAssertTrue(CacheClearing.isOwn(part, in: .source), part)
        }
        for name in ["notes.1a2b3c4d.part", "N45E006.hgt.part", "N45E006.hgt.1a2b3c4x.part", ".1a2b3c4d.part"] {
            XCTAssertFalse(CacheClearing.isOwn(name, in: .source), name)
        }
    }
}
