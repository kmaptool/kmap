#if !os(Windows)
import XCTest

@testable import kmap

final class RegionOutlinesTests: ReliefTestCase {
    private func served() -> Data {
        Data(PolyFile.text(name: "here", rings: [[(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)]]).utf8)
    }

    private func region(_ server: LoopbackServer, _ name: String, ending: String = "-latest.osm.pbf") -> Region {
        let box = BBox(minLon: 34, minLat: 44, maxLon: 35.9, maxLat: 45), url = server.url("/\(name)\(ending)")
        return Region(id: "test/\(name)", name: name, parentID: nil, pbfURL: url, bbox: box, boxes: [box])
    }

    private let missing = LoopbackServer.Reply(status: 404, headers: [("Content-Length", "0")])

    /// The contours and the relief would be cut by different ground.
    func testAllTheStepsOfABuildHaveTheFirstAnswer() async throws {
        let isThere = Locked(false), asked = Counter(), text = served(), missing = missing
        let server = try LoopbackServer { request in
            asked.increment()
            return isThere.withLock { $0 } ? .serving(text, to: request) : missing
        }
        addTeardownBlock { server.stop() }
        var recipe = context(workRoot: try scratchFolder()).recipe
        recipe.region = region(server, "here")
        let build = PipelineFixture.context(recipe, log: Log()), relief = Relief(build)
        let contours = await ContourLimits(context: build).outline()
        XCTAssertNil(contours)
        isThere.withLock { $0 = true }
        await relief.ground.trim(log: build.log) { false }
        await relief.outline.write(log: build.log)
        XCTAssertEqual(relief.ground.cells, [cell(44, 34), cell(44, 35)])
        XCTAssertFalse(FileTools.exists(relief.outline.file))
        XCTAssertEqual(asked.value, 1)
        XCTAssertEqual(
            build.log.snapshot().filter { $0.text.hasPrefix("region outlines not downloaded") }.count,
            1
        )
        let next = await RegionOutlines(of: recipe.regions, log: Log()).all()
        XCTAssertEqual(next.map { $0?.rings.count }, [1])
    }

    /// Or the extract itself would come down in place of it.
    func testAnAddressThatIsNotGeofabriksHasNoOutline() async throws {
        let asked = Counter(), text = served()
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(text, to: request)
        }
        addTeardownBlock { server.stop() }
        let outlines = await RegionOutlines(
            of: [region(server, "a-region-of-ones-own", ending: ".osm.pbf")],
            log: Log()
        ).all()
        XCTAssertNil(outlines[0])
        XCTAssertEqual(asked.value, 0)
    }

    func testAPassingFailureIsNoAnswer() async throws {
        let asked = Counter(), text = served()
        let server = try LoopbackServer { request in
            asked.increment()
            return asked.value == 1
                ? .init(status: 503, headers: [("Content-Length", "0")]) : .serving(text, to: request)
        }
        addTeardownBlock { server.stop() }
        let outlines = await RegionOutlines(of: [region(server, "here")], log: Log()).all()
        XCTAssertNotNil(outlines[0])
        XCTAssertEqual(asked.value, 2)
        let next = await RegionOutlines(of: [region(server, "here")], log: Log()).all()
        XCTAssertNotNil(next[0])
        XCTAssertEqual(asked.value, 2, "kept in the cache")
    }

    /// The waits for a server that is away would add up.
    func testTheRegionsAreAskedForSideBySide() async throws {
        let held = Locked(0), isTogether = Locked(false), text = served(), missing = missing
        let server = try LoopbackServer { request in
            held.withLock { $0 += 1 }
            for _ in 0..<200 where !isTogether.withLock({ $0 }) {
                if held.withLock({ $0 }) == 3 { isTogether.withLock { $0 = true } }
                usleep(10_000)
            }
            held.withLock { $0 -= 1 }
            return request.path.contains("two") ? missing : .serving(text, to: request)
        }
        addTeardownBlock { server.stop() }
        let regions = ["one", "two", "three"].map { region(server, $0) }
        let outlines = await RegionOutlines(of: regions, log: Log()).all()
        XCTAssertTrue(isTogether.withLock { $0 })
        XCTAssertEqual(outlines.map { $0 != nil }, [true, false, true], "by the order of the regions")
    }

    func testAStoppedStepDoesNotTakeTheAnswerFromAnother() async throws {
        let asked = Counter(), isHeld = Locked(true), text = served()
        let server = try LoopbackServer { request in
            asked.increment()
            for _ in 0..<500 where isHeld.withLock({ $0 }) { usleep(10_000) }
            return .serving(text, to: request)
        }
        addTeardownBlock { server.stop() }
        let outlines = RegionOutlines(of: [region(server, "here")], log: Log())
        let stopped = Task { await outlines.all() }, other = Task { await outlines.all() }
        try await eventually("a request") { asked.value == 1 }
        stopped.cancel()
        let none = await stopped.value
        isHeld.withLock { $0 = false }
        let some = await other.value
        XCTAssertNil(none[0])
        XCTAssertNotNil(some[0])
    }
}
#endif
