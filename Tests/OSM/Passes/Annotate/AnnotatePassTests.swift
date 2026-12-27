import XCTest

@testable import kmap

final class AnnotatePassTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-annotate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func path(_ name: String) -> URL { directory.appendingPathComponent(name) }

    private struct Collected: OSMSink {
        var nodes: [(id: Int64, tags: [String: String])] = []
        var ways: [(id: Int64, refs: [Int64], tags: [String: String])] = []

        mutating func node(
            id: Int64,
            lat: Double,
            lon: Double,
            tags: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            var pairs: [String: String] = [:]
            var i = tags.startIndex
            while i + 1 < tags.endIndex {
                pairs[block.text(Int(tags[i]))] = block.text(Int(tags[i + 1]))
                i += 2
            }
            nodes.append((id, pairs))
        }

        mutating func way(
            id: Int64,
            refs: ArraySlice<Int64>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            var pairs: [String: String] = [:]
            for (key, value) in zip(keys, values) {
                pairs[block.text(Int(key))] = block.text(Int(value))
            }
            ways.append((id, Array(refs), pairs))
        }
    }

    private func read(_ url: URL) throws -> Collected {
        var collected = Collected()
        try PBFReader(url: url).read(into: &collected)
        return collected
    }

    /// A track with a gate, a point whose description repeats its name, and a second track that
    /// ends 2 m short of the first.
    private func makeExtract() throws -> URL {
        let url = path("in.osm.pbf")
        let metre = 1 / GroundMetres.perDegree
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: 33.4, minLat: 44.4, maxLon: 33.6, maxLat: 44.6))
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: []),
            PBFNode(id: 2, lat: 44.5, lon: 33.502, tags: [("barrier", "gate")]),
            PBFNode(id: 3, lat: 44.5 + 2 * metre, lon: 33.501, tags: []),
            PBFNode(id: 4, lat: 44.502, lon: 33.501, tags: []),
            PBFNode(
                id: 5,
                lat: 44.51,
                lon: 33.51,
                tags: [
                    ("natural", "spring"), ("name", "Родник"),
                    ("description", "Родник")
                ]
            )
        ])
        writer.ways([
            PBFWay(id: 10, refs: [1, 2], tags: [("highway", "track")]),
            PBFWay(id: 11, refs: [3, 4], tags: [("highway", "path")])
        ])
        try writer.finish()
        return url
    }

    func testEverythingInTheExtractComesOutOfIt() throws {
        let source = try makeExtract()
        let out = path("out.osm.pbf")
        let pass = AnnotatePass(source: source, destination: out)
        let tally = try pass.run { _ in }

        let before = try read(source)
        let after = try read(out)
        XCTAssertEqual(after.nodes.map(\.id).sorted(), before.nodes.map(\.id).sorted())
        XCTAssertEqual(after.ways.map(\.id).sorted(), before.ways.map(\.id).sorted())
        XCTAssertGreaterThan(tally.copied + tally.rebuilt, 0)
    }

    /// A school mapped as its site and as a building with a yard, and no other change requested.
    func testARepeatedVenueOfAMultipolygonIsMarkedInTheOutput() throws {
        let source = path("school.osm.pbf"), school = [("amenity", "school"), ("name", "School 1")]
        let corners = [0, 0.004, 0.001, 0.003, 0.0015, 0.0025]
        let writer = try PBFWriter(to: source)
        var ways: [PBFWay] = []
        for (at, ends) in [(corners[0], corners[1]), (corners[2], corners[3]), (corners[4], corners[5])].enumerated() {
            let first = Int64(at * 4 + 1)
            let ring = [(ends.0, ends.0), (ends.0, ends.1), (ends.1, ends.1), (ends.1, ends.0)]
            writer.nodes(
                ring.enumerated().map { PBFNode(id: first + Int64($0), lat: 44 + $1.0, lon: 33 + $1.1, tags: []) }
            )
            let refs = [0, 1, 2, 3, 0].map { first + $0 }
            ways.append(PBFWay(id: Int64(at + 1), refs: refs, tags: at == 0 ? school : []))
        }
        writer.ways(ways)
        writer.relations([
            PBFRelation(
                id: 9,
                members: [PBFMember(kind: 1, ref: 2, role: "outer"), PBFMember(kind: 1, ref: 3, role: "inner")],
                tags: [("type", "multipolygon"), ("phone", "112")] + school
            )
        ])
        try writer.finish()
        var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
        pass.markDuplicateVenues = true
        let tally = try pass.run { _ in }
        XCTAssertEqual([tally.repeatedVenues, tally.venueContacts], [1, 1])
        XCTAssertEqual(try TagReader.read(path("out.osm.pbf")).ways[1]?["phone"], "112")
    }

    /// The reads are on other threads, where the cancellation of a task is not seen.
    func testAStopAskedForEndsThePassAndEveryScan() throws {
        let source = try makeExtract()
        var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
        pass.repair.radius = 10
        pass.markDuplicateVenues = true
        // Counted, as the check after the scans would end the pass alone.
        let asked = Locked(0)
        pass.shouldStop = {
            asked.withLock { $0 += 1 }
            return true
        }
        XCTAssertThrowsError(try pass.run { _ in }) { XCTAssertTrue($0 is CancellationError, "\($0)") }
        XCTAssertGreaterThanOrEqual(asked.withLock { $0 }, 4, "each of the 3 scans asked as well")
        XCTAssertThrowsError(try BarrierScan(url: source, shouldStop: { true }).tags()) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertThrowsError(try VenueScan(url: source, shouldStop: { true }).keepers().repeated) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertThrowsError(try RoadNetworkLoader(url: source, shouldStop: { true }).load()) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertThrowsError(try WaterScan(url: source, shouldStop: { true }).bodies()) {
            XCTAssertTrue($0 is CancellationError)
        }
        var rewriter = PBFRewriter(url: source, plan: RepairPlan(), language: "en")
        rewriter.shouldStop = { true }
        XCTAssertThrowsError(try rewriter.write(to: path("rewritten.osm.pbf"))) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    func testTheGateIsToldWhatItStandsOn() throws {
        let source = try makeExtract()
        let out = path("out.osm.pbf")
        _ = try AnnotatePass(source: source, destination: out).run { _ in }
        let gate = try read(out).nodes.first { $0.id == 2 }
        XCTAssertEqual(gate?.tags["kmap:on"], "path")
        XCTAssertEqual(gate?.tags["barrier"], "gate")
    }

    func testADescriptionRepeatingTheNameGoesOnlyWhenAsked() throws {
        let source = try makeExtract()
        let kept = path("kept.osm.pbf")
        _ = try AnnotatePass(source: source, destination: kept).run { _ in }
        XCTAssertEqual(
            try read(kept).nodes.first { $0.id == 5 }?.tags["description"],
            "Родник"
        )

        let tidied = path("tidied.osm.pbf")
        var pass = AnnotatePass(source: source, destination: tidied)
        pass.labels.dropsRepeatedDescriptions = true
        let tally = try pass.run { _ in }
        XCTAssertEqual(tally.droppedDescriptions, 1)
        XCTAssertNil(try read(tidied).nodes.first { $0.id == 5 }?.tags["description"])
        XCTAssertEqual(try read(tidied).nodes.first { $0.id == 5 }?.tags["name"], "Родник")
    }

    func testTheRoadsAreLeftExactlyAsOSMHasThemWhenTheRadiusIsZero() throws {
        let source = try makeExtract()
        let out = path("out.osm.pbf")
        let tally = try AnnotatePass(source: source, destination: out).run { _ in }
        XCTAssertEqual(tally.addedNodes, 0)
        XCTAssertEqual(tally.addedWays, 0)
        let after = try read(out)
        XCTAssertEqual(after.ways.first { $0.id == 11 }?.refs, [3, 4])
    }

    func testAGapIsClosedWhenTheRadiusAllowsIt() throws {
        let source = try makeExtract()
        let out = path("out.osm.pbf")
        var pass = AnnotatePass(source: source, destination: out)
        pass.repair.radius = 5
        var log: [String] = []
        _ = try pass.run { log.append($0) }
        XCTAssertTrue(log.contains { $0.contains("joined") }, log.joined(separator: "\n"))

        let after = try read(out)
        let track: [Int64] = after.ways.first { $0.id == 10 }?.refs ?? []
        let joined: [Int64] = after.ways.first { $0.id == 11 }?.refs ?? []
        XCTAssertFalse(
            Set(track).intersection(Set(joined)).isEmpty,
            "the two ways still share nothing"
        )
    }

    /// The path is lengthened at its start to a new node on the track.
    func testAnEndOnAKerbIsLengthenedNotMoved() throws {
        for refs: [Int64] in [[3, 4], [4, 3]] { try assertLengthened(refs) }
    }

    private func assertLengthened(_ refs: [Int64]) throws {
        let url = path("kerb-\(refs[0]).osm.pbf")
        let metre = 1 / GroundMetres.perDegree
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: 33.4, minLat: 44.4, maxLon: 33.6, maxLat: 44.6))
        let end = (lat: 44.5 + 3 * metre, lon: 33.501)
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: []),
            PBFNode(id: 2, lat: 44.5, lon: 33.502, tags: []),
            PBFNode(id: 3, lat: end.lat, lon: end.lon, tags: []),
            PBFNode(id: 4, lat: 44.502, lon: 33.501, tags: []),
            PBFNode(id: 6, lat: end.lat, lon: 33.5005, tags: []),
            PBFNode(id: 7, lat: end.lat, lon: 33.5015, tags: [])
        ])
        writer.ways([
            PBFWay(id: 10, refs: [1, 2], tags: [("highway", "track")]),
            PBFWay(id: 11, refs: refs, tags: [("highway", "path")]),
            PBFWay(id: 12, refs: [6, 3, 7], tags: [("barrier", "kerb")])
        ])
        try writer.finish()

        let out = path("out.osm.pbf")
        var pass = AnnotatePass(source: url, destination: out)
        pass.repair.radius = 5
        _ = try pass.run { _ in }
        let after = try read(out)
        let track = try XCTUnwrap(after.ways.first { $0.id == 10 }?.refs)
        let footway = try XCTUnwrap(after.ways.first { $0.id == 11 }?.refs)
        XCTAssertEqual(footway.count, 3, "\(footway)")
        let atStart = refs[0] == 3
        XCTAssertEqual(Array(atStart ? footway.dropFirst() : footway.dropLast()), refs)
        XCTAssertTrue(track.contains(atStart ? footway[0] : footway[2]), "\(track)")
        XCTAssertEqual(after.ways.first { $0.id == 12 }?.refs, [6, 3, 7])
    }

    /// The track comes back to node 1 and goes on to 3, past the path. Its nodes from 91 are not in
    /// the extract.
    func testAPathIsJoinedToTheRightPartOfATrackThatReturns() throws {
        let metre = 1 / GroundMetres.perDegree
        func node(_ id: Int64, _ east: Double, _ north: Double) -> PBFNode {
            PBFNode(id: id, lat: north * metre, lon: east * metre, tags: [])
        }
        let source = path("spur.osm.pbf")
        let writer = try PBFWriter(to: source)
        writer.nodes([node(1, 0, 0), node(2, 0, 300), node(3, 500, 0), node(5, 200, -1), node(6, 200, -90)])
        writer.ways([
            PBFWay(id: 10, refs: [91, 92, 93, 94, 1, 2, 1, 3], tags: [("highway", "track")]),
            PBFWay(id: 20, refs: [6, 5], tags: [("highway", "path")])
        ])
        try writer.finish()
        let out = path("out.osm.pbf")
        var pass = AnnotatePass(source: source, destination: out)
        pass.repair.radius = 5
        _ = try pass.run { _ in }
        XCTAssertEqual(try read(out).ways.first { $0.id == 10 }?.refs, [91, 92, 93, 94, 1, 2, 1, 5, 3])
    }

    /// 2 paths end behind a kerb, the second one within reach only in the second repair.
    func testARepairedExtractRepairedAgainHasNoIDTwice() throws {
        let metre = 1 / GroundMetres.perDegree
        func node(_ id: Int64, _ lat: Double, _ metres: Double) -> PBFNode {
            PBFNode(id: id, lat: lat, lon: 1.5 + metres * metre, tags: [])
        }
        let source = path("kerb.osm.pbf")
        let writer = try PBFWriter(to: source)
        writer.nodes([
            node(1, 42.5, 0), node(2, 42.51, 0), node(3, 42.5, 1), node(4, 42.51, 1),
            node(5, 42.502, 2), node(6, 42.502, 300), node(7, 42.506, 5), node(8, 42.506, 300)
        ])
        writer.ways([
            PBFWay(id: 10, refs: [1, 2], tags: [("highway", "residential")]),
            PBFWay(id: 11, refs: [3, 4], tags: [("barrier", "kerb")]),
            PBFWay(id: 12, refs: [5, 6], tags: [("highway", "path")]),
            PBFWay(id: 13, refs: [7, 8], tags: [("highway", "path")])
        ])
        try writer.finish()
        let once = path("once.osm.pbf"), twice = path("twice.osm.pbf")
        for (source, destination, radius) in [(source, once, 2.0), (once, twice, 8.0)] {
            var pass = AnnotatePass(source: source, destination: destination)
            pass.repair.radius = radius
            pass.repair.bridgesObstacles = true
            XCTAssertEqual(try pass.run { _ in }.addedWays, 1)
        }
        let after = try read(twice)
        XCTAssertEqual(after.nodes.count, 12)
        XCTAssertEqual(Set(after.nodes.map(\.id)).count, 12)
        XCTAssertEqual(Set(after.ways.map(\.id)).count, 6)
    }

    func testAFailedScanFailsThePass() throws {
        let (source, out) = (path("damaged.osm.pbf"), path("out.osm.pbf"))
        try FileTools.write("no extract", to: source)
        var pass = AnnotatePass(source: source, destination: out)
        pass.repair.radius = 5
        pass.markDuplicateVenues = true
        XCTAssertThrowsError(try pass.run { _ in })
        XCTAssertFalse(FileTools.exists(out))
    }

    func testElevationAlreadyAtHandHoldsNothingUp() throws {
        // As on a rebuild.
        let source = try makeExtract()
        var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
        pass.repair.radius = 5
        let tiles = Gate<[URL]>()
        tiles.open([])
        pass.repair.terrain = .awaited(tiles)
        let held = Locked<[Bool]>([])
        pass.onHeld = { value in held.withLock { $0.append(value) } }
        _ = try pass.run { _ in }
        XCTAssertEqual(held.withLock { $0 }, [])
    }

    func testElevationThatIsOnItsWayIsAwaited() throws {
        var pass = AnnotatePass(source: try makeExtract(), destination: path("out.osm.pbf"))
        pass.repair.radius = 5
        let tiles = Gate<[URL]>()
        pass.repair.terrain = .awaited(tiles)
        let held = Locked<[Bool]>([])
        // The wait ends only after `onHeld`.
        pass.onHeld = { value in
            held.withLock { $0.append(value) }
            if value { tiles.open([]) }
        }
        _ = try pass.run { _ in }
        XCTAssertEqual(held.withLock { $0 }, [true, false])
    }

    func testContourFilesAreFoldedIn() throws {
        let source = try makeExtract()
        let contours = path("contours.osm.pbf")
        let writer = try PBFWriter(to: contours)
        writer.header()
        writer.nodes(
            (1...10).map {
                PBFNode(id: 20_000_000_000 + Int64($0), lat: 44.5, lon: 33.5, tags: [])
            }
        )
        writer.ways([
            PBFWay(
                id: 5_000_000_001,
                refs: (1...10).map { 20_000_000_000 + Int64($0) },
                tags: [("contour", "elevation"), ("ele", "100")]
            )
        ])
        try writer.finish()

        let out = path("out.osm.pbf")
        var pass = AnnotatePass(source: source, destination: out)
        pass.contours = [contours]
        let tally = try pass.run { _ in }
        XCTAssertGreaterThan(tally.contourBlocks, 0)

        let after = try read(out)
        XCTAssertTrue(after.ways.contains { $0.id == 5_000_000_001 })
        XCTAssertTrue(after.nodes.contains { $0.id == 20_000_000_001 })
        XCTAssertTrue(after.ways.contains { $0.id == 10 })
    }

    func testTheLogSaysWhatWasDone() throws {
        let source = try makeExtract()
        var log: [String] = []
        var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
        pass.labels.dropsRepeatedDescriptions = true
        _ = try pass.run { log.append($0) }
        let text = log.joined(separator: "\n")
        XCTAssertTrue(text.contains("annotated"), text)
        XCTAssertTrue(text.contains("description"), text)
    }

    /// Every choice of the pass, and all that the scans find, is to reach the rewrite.
    func testTheChoicesAndTheFindsReachTheRewrite() throws {
        let source = path("choices.osm.pbf")
        let persian = "\u{0645}\u{06CC}\u{200C}\u{0631}\u{0648}\u{0645}"
        let writer = try PBFWriter(to: source)
        func corner(_ id: Int64, _ lat: Double, _ lon: Double) -> PBFNode {
            PBFNode(id: id, lat: 44 + lat, lon: 33 + lon, tags: [])
        }
        writer.nodes([
            corner(1, 0, 0), corner(2, 0, 0.01), corner(3, 0.01, 0.01), corner(4, 0.01, 0),
            corner(5, 0.002, 0.002), corner(6, 0.002, 0.004), corner(7, 0.004, 0.004), corner(8, 0.004, 0.002),
            PBFNode(id: 9, lat: 44.5, lon: 33.5, tags: [("name", "ბათუმი"), ("name:en", "Batumi")]),
            PBFNode(id: 10, lat: 44.5, lon: 33.5, tags: [("name", persian)]),
            PBFNode(id: 11, lat: 44.5, lon: 33.5, tags: [("name", "\u{1F600} Hut")]),
            PBFNode(id: 12, lat: 44.5, lon: 33.5, tags: [("name", "Кафе"), ("name:en", "Cafe")])
        ])
        writer.ways([
            PBFWay(id: 20, refs: [1, 2, 3, 4, 1], tags: [("amenity", "cafe"), ("name", "A")]),
            PBFWay(id: 21, refs: [5, 6, 7, 8, 5], tags: [("amenity", "cafe")]),
            PBFWay(id: 22, refs: [9, 10], tags: [("highway", "via_ferrata")])
        ])
        try writer.finish()

        func written(_ change: (inout AnnotatePass) -> Void) throws -> Collected {
            var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
            change(&pass)
            _ = try pass.run { _ in }
            return try read(path("out.osm.pbf"))
        }
        func name(_ id: Int64, _ found: Collected) -> String? { found.nodes.first { $0.id == id }?.tags["name"] }

        let plain = try written { _ in }
        XCTAssertEqual(plain.nodes.filter { $0.tags[KmapTag.ferrataEnd] != nil }.map(\.id), [9, 10])
        XCTAssertEqual(name(11, plain), "\u{1F600} Hut")
        let marked = try written { $0.markDuplicateVenues = true }
        XCTAssertEqual(marked.ways.filter { $0.tags[KmapTag.repeatedVenue] != nil }.map(\.id), [21])
        let cyrillic = try written {
            $0.labels.cleans = true
            $0.labels.nameOrder = ["name"]
            $0.labels.codePage = CodePage.cyrillic
        }
        XCTAssertEqual(name(9, cyrillic), "Batumi")
        XCTAssertEqual(name(12, cyrillic), "Кафе")
        XCTAssertEqual(name(10, cyrillic)?.unicodeScalars.count, persian.unicodeScalars.count - 1)
        XCTAssertEqual(name(11, cyrillic), "Hut")
        let arabic = try written {
            $0.labels.cleans = true
            $0.labels.keepsJoiners = true
            $0.labels.nameOrder = ["name"]
            $0.labels.codePage = CodePage.arabic
        }
        XCTAssertEqual(name(10, arabic), persian)
    }

    /// The scans are done by then.
    func testAStopAfterTheScansEndsTheRewrite() throws {
        let source = try makeExtract()
        var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
        let hasScanned = Locked(false)
        pass.shouldStop = { hasScanned.withLock { $0 } }
        // Logged after the scans and before the rewrite, the repair has its lines there.
        pass.repair.radius = 10
        XCTAssertThrowsError(try pass.run { _ in hasScanned.withLock { $0 = true } }) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertFalse(FileTools.exists(path("out.osm.pbf")))
    }

    func testALinkIsNamedInTheLanguageOfTheMap() throws {
        let source = path("fence.osm.pbf")
        let metre = 1 / GroundMetres.perDegree
        let writer = try PBFWriter(to: source)
        func node(_ id: Int64, _ metres: Double, _ lon: Double) -> PBFNode {
            PBFNode(id: id, lat: 44.5 + metres * metre, lon: lon, tags: [])
        }
        writer.nodes([
            node(1, 0, 33.5), node(2, 0, 33.502), node(3, 3, 33.501), node(4, 200, 33.501),
            node(5, 1.5, 33.5005), node(6, 1.5, 33.5015)
        ])
        writer.ways([
            PBFWay(id: 10, refs: [1, 2], tags: [("highway", "track")]),
            PBFWay(id: 11, refs: [3, 4], tags: [("highway", "path")]),
            PBFWay(id: 12, refs: [5, 6], tags: [("barrier", "kerb"), ("height", "1")])
        ])
        try writer.finish()
        for (language, start) in [("ru", "Перемычка"), ("en", "Repaired link")] {
            var pass = AnnotatePass(source: source, destination: path("out.osm.pbf"))
            pass.repair.radius = 5
            pass.repair.bridgesObstacles = true
            pass.language = language
            _ = try pass.run { _ in }
            let link = try read(path("out.osm.pbf")).ways.first { $0.tags[KmapTag.repair] != nil }
            XCTAssertEqual(link?.tags["name"]?.hasPrefix(start), true, "\(language): \(link?.tags ?? [:])")
        }
    }
}
