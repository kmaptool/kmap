#if !os(Windows)
import XCTest

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@testable import kmap

final class ExtractProbeTests: XCTestCase {
    /// A request that waits for a connection may run out of time.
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
}
#endif
