import XCTest

@testable import kmap

/// The ground recover reads, on real maps and the cached Geofabrik index. Maps and expectations
/// live outside the repository, see `LocalTestMaps`; skipped where absent.
final class GroundChoiceRealMapTests: XCTestCase {
    private static var index: RegionIndex?

    func testEveryMapReadsTheGroundItIsMadeOf() throws {
        let expectations = LocalTestMaps.load()?.suggestion ?? []
        try XCTSkipUnless(!expectations.isEmpty, "no local map expectations")
        let index = try loadedIndex()
        var seen = 0
        for expectation in expectations {
            let url = URL(fileURLWithPath: expectation.path)
            guard FileTools.exists(url) else { continue }
            seen += 1

            let drawn = DrawnGround(of: url)
            let ground = GroundChoice(drawn: drawn, index: index).toRead()
            // What recover fetches first: the regions holding most of the map, until they hold
            // enough of it.
            var fetched: [RegionStance] = []
            for candidate in ground where fetched.reduce(0, { $0 + $1.share }) < StyleRecovery.leastShare {
                fetched.append(candidate)
            }
            let listed = ground.map {
                String(format: "%@ (share %.0f%%, inside %.0f%%)", $0.region.id, $0.share * 100, $0.inside * 100)
            }.joined(separator: ", ")

            XCTAssertFalse(fetched.isEmpty, "\(url.lastPathComponent): nothing to read")
            if !expectation.first.isEmpty {
                XCTAssertEqual(fetched.first?.region.id, expectation.first, "\(url.lastPathComponent): \(listed)")
            }
            for banned in expectation.never {
                XCTAssertFalse(
                    fetched.contains { $0.region.id == banned },
                    "\(url.lastPathComponent) fetched \(banned): \(listed)"
                )
            }
        }
        try XCTSkipUnless(seen > 0, "none of the listed maps is on this machine")
    }

    /// The index the application fetched, named outright as tests sandbox `Paths`; reading it
    /// changes nothing.
    private func loadedIndex() throws -> RegionIndex {
        if let held = Self.index { return held }
        let cached = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".kmap/cache/geofabrik-index.json")
        try XCTSkipUnless(FileTools.exists(cached), "no cached Geofabrik index")
        let fresh = RegionIndex()
        try fresh.parse(try Data(contentsOf: cached))
        Self.index = fresh
        return fresh
    }
}
