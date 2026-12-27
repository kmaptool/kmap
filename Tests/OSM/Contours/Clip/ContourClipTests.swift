import XCTest

@testable import kmap

final class ContourClipTests: XCTestCase {
    /// Without the longitudes from 1 to 2.
    private struct Gap: ContourGround {
        let cell = 0.01

        func keeps(lat: Double, lon: Double) -> Bool { !(1.0...2.0).contains(lon) }
    }

    private func clipped(
        _ points: [(Double, Double)],
        closed: Bool,
        shortest: Double = 0
    ) -> [[(lat: Double, lon: Double)]] {
        let line = ContourLine(elevation: 10, points: points.map { (lat: $0.0, lon: $0.1) }, closed: closed)
        let made = ContourClip(ground: Gap(), halvings: 10, shortest: shortest).clip([line])
        XCTAssertTrue(made.allSatisfy { !$0.closed && $0.elevation == 10 })
        return made.map(\.points)
    }

    /// Wherever it begins.
    func testAClosedLineCutOnceIsOnePiece() throws {
        let ring = [(0.0, 0.0), (0, 1.5), (0.5, 1.5), (0.5, 0)]
        for start in 0..<4 {
            let turned = (0...4).map { ring[(start + $0) % 4] }, pieces = clipped(turned, closed: true)
            XCTAssertEqual(pieces.count, 1, "\(start)")
            let piece = try XCTUnwrap(pieces.first)
            XCTAssertEqual(piece.count, 4, "\(start)")
            for end in [piece.first, piece.last] { XCTAssertEqual(try XCTUnwrap(end).lon, 1, accuracy: 1e-4) }
        }
        XCTAssertEqual(clipped([(0, 0), (0, 1.5), (0.5, 1.5), (0.5, 0)], closed: false).count, 2, "an open one")
    }

    /// 0.2 deg of it, in 2 halves, are on the ground.
    func testAScrapOfAClosedLineIsMeasuredWhole() {
        let notch = [(0.0, 0.95), (0.0, 1.5), (0.1, 1.5), (0.1, 0.95), (0.0, 0.95)]
        for (metres, count) in [(0.15, 1), (0.25, 0)] {
            let shortest = metres * GroundMetres.perDegree
            XCTAssertEqual(clipped(notch, closed: true, shortest: shortest).count, count, "\(metres)")
        }
        // The other half of an open line may be next door.
        XCTAssertEqual(clipped(Array(notch.dropLast()), closed: false, shortest: 1e6).count, 2)
    }

    /// A sum of its steps may miss the point by the last bit, and make it twice.
    func testAPointThatTheGroundBeginsAtIsMadeOnce() throws {
        for end in stride(from: 0.9901, to: 1, by: 0.0007) {
            let line = ContourLine(elevation: 10, points: [(0, 2.0), (0, end), (0, 0.5)], closed: false)
            let piece = try XCTUnwrap(ContourClip(ground: Gap()).clip([line]).first)
            XCTAssertEqual(piece.points.map(\.lon), [end, 0.5])
        }
    }

    func testAWholeLineStaysClosed() {
        let line = ContourLine(elevation: 1, points: [(0, 0), (0, 0.5), (0.5, 0), (0, 0)], closed: true)
        XCTAssertEqual(ContourClip(ground: Gap()).clip([line]).map(\.closed), [true])
    }
}
