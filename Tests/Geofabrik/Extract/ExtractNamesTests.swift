import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class ExtractNamesTests: XCTestCase {
    private let latest = URL(string: "https://download.geofabrik.de/russia/crimean-fed-district-latest.osm.pbf")!
    private let today = ISO8601DateFormatter().date(from: "2026-10-01T09:00:00Z")!

    func testTheDatedNamesRunBackFromTodayInUTC() {
        let early = ISO8601DateFormatter().date(from: "2026-03-01T00:30:00Z")!
        XCTAssertEqual(
            ExtractNames.dated(for: latest, today: early).prefix(3).map(\.lastPathComponent),
            [
                "crimean-fed-district-260301.osm.pbf", "crimean-fed-district-260228.osm.pbf",
                "crimean-fed-district-260227.osm.pbf"
            ]
        )
        XCTAssertEqual(ExtractNames.dated(for: latest, today: early).count, 7)
        XCTAssertTrue(ExtractNames.dated(for: URL(string: "https://example.org/some.osm.pbf")!).isEmpty)
    }

    func testTheSumIsBesideTheFileAndNotInItsQuery() throws {
        for (file, sum) in [
            ("https://a.org/x-latest.osm.pbf", "https://a.org/x-latest.osm.pbf.md5"),
            ("https://a.org/x%20y.osm.pbf?sig=a%2Fb&t=1", "https://a.org/x%20y.osm.pbf.md5?sig=a%2Fb&t=1")
        ] {
            XCTAssertEqual(ExtractNames.checksum(of: try XCTUnwrap(URL(string: file)))?.absoluteString, sum)
        }
    }
}
