import XCTest

@testable import kmap

/// The element reader on real maps against mkgmap's reading: their dumps agreed byte for byte.
/// Expectations are counts and checksums; maps and expectations live outside the repository, see
/// `LocalTestMaps`.
final class ImgElementsRealMapTests: XCTestCase {
    func testTheReaderStillReadsWhatMkgmapReads() throws {
        let expectations = LocalTestMaps.load()?.reader ?? []
        try XCTSkipUnless(!expectations.isEmpty, "no local map expectations")
        // The largest map is a gigabyte of dump and a minute in a debug build: read on request
        // only.
        let long = ProcessInfo.processInfo.environment["KMAP_LONG_TESTS"] != nil
        var seen = 0
        for map in (long ? expectations : Array(expectations.prefix(1))) {
            let url = URL(fileURLWithPath: map.path)
            guard FileTools.exists(url), map.ground.count == 4 else { continue }
            seen += 1

            let ground = BBox(
                minLon: map.ground[1],
                minLat: map.ground[0],
                maxLon: map.ground[3],
                maxLat: map.ground[2]
            )
            var dump = ElementDump()
            try ImgElements(img: url, grounds: [ImgGround(ground)], extendedAreasAndPoints: false).read(tick: {}) {
                kind,
                type,
                coords in
                let from = dump.cells.count
                for c in coords { dump.cells.append(GarminGrid.pack(latUnit: c.lat, lonUnit: c.lon)) }
                dump.elements.append(
                    DumpedElement(
                        kind: kind,
                        type: type,
                        from: Int32(from),
                        count: Int32(coords.count)
                    )
                )
            }
            XCTAssertEqual(dump.count, map.elements, url.lastPathComponent)
            XCTAssertEqual(dump.cells.count, map.vertices, url.lastPathComponent)

            let file = FileManager.default.temporaryDirectory
                .appendingPathComponent("kmap-reader-\(UUID().uuidString).bin")
            defer { try? FileManager.default.removeItem(at: file) }
            try ElementDumpFile(url: file).write(dump)
            var digest = MD5()
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            while let chunk = try handle.read(upToCount: 1 << 24), !chunk.isEmpty {
                chunk.withUnsafeBytes { digest.update($0) }
            }
            XCTAssertEqual(MD5.hex(digest.finalize()), map.md5, url.lastPathComponent)
        }
        try XCTSkipUnless(seen > 0, "none of the listed maps is on this machine")
    }

    func testTheCensusAndTheReadingMakeUpTheMap() throws {
        let expectations = LocalTestMaps.load()?.reader ?? []
        try XCTSkipUnless(!expectations.isEmpty, "no local map expectations")
        guard let map = expectations.first(where: { FileTools.exists(URL(fileURLWithPath: $0.path)) }),
            map.ground.count == 4
        else { throw XCTSkip("none of the listed maps is on this machine") }
        let url = URL(fileURLWithPath: map.path)
        // Half the listed ground, so elements lie either side of its edge.
        let ground = BBox(
            minLon: map.ground[1],
            minLat: map.ground[0],
            maxLon: (map.ground[1] + map.ground[3]) / 2,
            maxLat: map.ground[2]
        )
        func sum(_ tallies: [SubdivisionTally]) -> [Int: Int] {
            var out: [Int: Int] = [:]
            for tally in tallies {
                for (slot, count) in tally.codes { out[slot, default: 0] += count }
            }
            return out
        }
        let whole = sum(try OffGroundCensus(img: url, grounds: [], stop: StopFlag()).tallies())
        var read = sum(try OffGroundCensus(img: url, grounds: [ImgGround(ground)], stop: StopFlag()).tallies())
        var onGround = 0
        try ImgElements(img: url, grounds: [ImgGround(ground)], extendedAreasAndPoints: true).read(tick: {}) {
            (kind: ElementKind, type: Int, _: [ImgCoord]) in
            read[Evidence.slot(kind, type), default: 0] += 1
            onGround += 1
        }
        XCTAssertGreaterThan(onGround, 0, "nothing of the map lies on the ground")
        XCTAssertGreaterThan(whole.values.reduce(0, +), onGround, "nothing of the map lies off the ground")
        XCTAssertEqual(read, whole)
    }

    func testRandomDamageToARealMapIsRefusedOrReadNeverFatal() throws {
        // Every TRE and RGN offset comes from the file: a damaged map must throw or read short,
        // never trap.
        let maps = (LocalTestMaps.load()?.reader ?? []).map { URL(fileURLWithPath: $0.path) }
            .filter { FileTools.exists($0) && FileTools.size(of: $0) <= 32 << 20 }
        guard let smallest = maps.min(by: { FileTools.size(of: $0) < FileTools.size(of: $1) }) else {
            throw XCTSkip("no local map under 32 MB")
        }
        let whole = [UInt8](try Data(contentsOf: smallest))
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-damage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var random = SplitMix64(state: 20_260_930)
        let planet = ImgGround(BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90))
        for i in 0..<120 {
            var bytes = whole
            for _ in 0...Int.random(in: 0...3, using: &random) {
                let at = Int.random(in: 0..<bytes.count, using: &random)
                switch Int.random(in: 0..<3, using: &random) {
                case 0: bytes[at] = UInt8.random(in: 0...255, using: &random)
                case 1: for k in at..<min(bytes.count, at + 16) { bytes[k] = 0xFF }
                default: bytes.removeSubrange(at..<min(bytes.count, at + Int.random(in: 1...4096, using: &random)))
                }
            }
            let url = folder.appendingPathComponent("damaged-\(i).img")
            try FileTools.write(Data(bytes), to: url)
            _ = try? ImgElements(img: url, grounds: [planet], extendedAreasAndPoints: true).read(tick: {}) { _, _, _ in
            }
        }
    }
}
