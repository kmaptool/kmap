#if !os(Windows)
import XCTest

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@testable import kmap

final class ExtractProbeTests: XCTestCase {
    /// A request that waits for a connection may time out.
    func testNoMoreAreAskedAtOnceThanThereAreConnections() async throws {
        let asked = Locked((now: 0, most: 0))
        let server = try LoopbackServer { request in
            asked.withLock { asked in
                asked.now += 1
                asked.most = max(asked.most, asked.now)
            }
            usleep(20_000)
            asked.withLock { $0.now -= 1 }
            return .serving(Data(count: 10), to: request)
        }
        addTeardownBlock { server.stop() }
        let regions = (0..<30).map { index in
            Region(
                id: "\(index)",
                name: "\(index)",
                parentID: nil,
                pbfURL: server.url("/\(index)-latest.osm.pbf"),
                bbox: .empty,
                boxes: []
            )
        }
        let record = ServerRecord()
        let answers = try await ExtractProbe.ask(regions, server: record)
        XCTAssertTrue(record.hasAnswered(server.url("/")))
        XCTAssertEqual(answers.map { $0.source?.info.size }, Array(repeating: 10, count: 30))
        XCTAssertLessThanOrEqual(
            asked.withLock { $0.most },
            URLSession.shared.configuration.httpMaximumConnectionsPerHost
        )
    }

    /// Otherwise each region would wait for it.
    func testAServerThatAnswersNothingIsGivenUp() async throws {
        for path in ["/gone-latest.osm.pbf", "/here-latest.osm.pbf"] {
            let server = try LoopbackServer { request in
                request.path.hasPrefix("/here")
                    ? .serving(Data(count: 10), to: request) : .init(status: 0, isDropped: true)
            }
            addTeardownBlock { server.stop() }
            let record = ServerRecord()
            let regions = ["/gone-latest.osm.pbf", path].map { path in
                Region(id: path, name: path, parentID: nil, pbfURL: server.url(path), bbox: .empty, boxes: [])
            }
            let probes = try await ExtractProbe.ask(regions, server: record)
            XCTAssertNotNil(probes[0].refused)
            XCTAssertEqual(record.isGivenUp(server.url(path)), probes[1].source == nil, path)
        }
    }

    /// As for a region probed long before its turn.
    func testAProbeOfOneRegionGivesUpASilentServerToo() async throws {
        let server = try LoopbackServer { _ in .init(status: 0, isDropped: true) }
        addTeardownBlock { server.stop() }
        let record = ServerRecord(), url = server.url("/gone-latest.osm.pbf")
        let probe = await ExtractProbe.ask(url, server: record)
        XCTAssertNotNil(probe.refused)
        XCTAssertTrue(record.isGivenUp(url))
    }

    /// Then the file itself is still waited for, and its checksum asked.
    func testAServerWhoseAliasAloneIsSilentIsNotGivenUp() async throws {
        let server = try LoopbackServer { request in
            request.path.contains("-latest") ? .init(status: 0, isDropped: true) : .init(status: 404)
        }
        addTeardownBlock { server.stop() }
        let record = ServerRecord(), url = server.url("/here-latest.osm.pbf")
        let probe = await ExtractProbe.ask(url, server: record)
        XCTAssertNotNil(probe.refused)
        XCTAssertTrue(record.hasAnswered(url))
    }

    /// The file is then asked of the other one.
    func testAServerThatARedirectLeadsToHasAnswered() async throws {
        let mirror = try LoopbackServer { .serving(Data(count: 10), to: $0) }
        let there = mirror.url("/here-261201.osm.pbf")
        let server = try LoopbackServer { _ in .init(status: 302, headers: [("Location", there.absoluteString)]) }
        addTeardownBlock {
            server.stop()
            mirror.stop()
        }
        let record = ServerRecord()
        let probe = await ExtractProbe.ask(server.url("/here-latest.osm.pbf"), server: record)
        XCTAssertEqual(probe.source?.url, there)
        XCTAssertTrue(record.hasAnswered(there))
    }
}
#endif
