import XCTest

@testable import kmap

final class DEMCostAnswerTests: XCTestCase {
    private func estimate(
        wanted: Int = 4,
        bytes: Int64?,
        exact: Bool = false,
        archives: Int = 0,
        note: String? = nil
    ) -> ElevationEstimate {
        ElevationEstimate(
            source: "s",
            cells: 5,
            cached: 1,
            held: 1,
            wanted: wanted,
            published: 3,
            bytes: bytes,
            exact: exact,
            sampled: 2,
            archives: archives,
            note: note
        )
    }

    private func said(_ estimates: [ElevationEstimate]) -> [String] {
        CLICapture.of {
            _ = DEMCostAnswer(regions: [], sources: "s", cells: 5, estimates: estimates, seconds: 0).give()
        }.out.split(separator: "\n").dropFirst().map(String.init)
    }

    func testEachSourceSaysHowItsWeightIsKnown() {
        let megabyte = Fmt.bytes(1_000_000)
        for (estimate, line) in [
            (estimate(wanted: 0, bytes: 0), "nothing to fetch — cached or already covered"),
            (estimate(bytes: 1_000_000, exact: true), "about \(megabyte) — 3 tile(s), exact size"),
            (
                estimate(bytes: 1_000_000, archives: 2, note: "why"),
                "about \(megabyte) — 2 zone archive(s), estimated from 2 · why"
            ),
            (estimate(bytes: 0), "nothing to fetch"), (estimate(bytes: nil), "4 cell(s), unmeasured"),
            (estimate(bytes: nil, note: "why"), "why")
        ] {
            XCTAssertEqual(said([estimate]), ["s: 1 cached · " + line])
        }
    }

    func testTheSumIsSaidWhereMoreThan1SourceWeighs() {
        let one = estimate(bytes: 1_000_000)
        XCTAssertEqual(said([one, one]).last, "\(Fmt.bytes(2_000_000)) to download in all")
        XCTAssertEqual(said([one, estimate(bytes: nil)]).count, 2)
        XCTAssertEqual(said([one, one, estimate(bytes: nil)]).last, "\(Fmt.bytes(2_000_000))+ to download in all")
    }

    func testTheWholeIsUnknownWhereASourceIs() {
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        for (estimates, total) in [
            ([estimate(bytes: 5), estimate(bytes: nil)], "null"), ([estimate(wanted: 0, bytes: nil)], "0"),
            ([estimate(bytes: 5), estimate(bytes: 6)], "11")
        ] {
            let out = CLICapture.of {
                CLIOutput.begin(CLIOptions(json: true), command: "dem-cost")
                _ = DEMCostAnswer(regions: [], sources: "s", cells: 5, estimates: estimates, seconds: 0).give()
            }.out
            XCTAssertTrue(out.contains("\"totalBytes\":\(total)"), out)
        }
    }

    func testNoSourceWeighedIsAFailure() {
        func code(_ estimates: [ElevationEstimate]) -> Int32 {
            var code: Int32 = -1
            _ = CLICapture.of {
                code = DEMCostAnswer(regions: [], sources: "s", cells: 5, estimates: estimates, seconds: 0).give()
            }
            return code
        }
        XCTAssertEqual(code([estimate(bytes: nil), estimate(bytes: nil)]), CLIExit.failed)
        XCTAssertEqual(code([estimate(bytes: nil), estimate(bytes: 5)]), 0)
        XCTAssertEqual(code([estimate(wanted: 0, bytes: nil)]), 0)
    }

    func testARegionWithoutElevationCostsNothing() {
        var code: Int32 = -1
        _ = CLICapture.of {
            code = DEMCostAnswer(regions: [], sources: "s", cells: 0, estimates: [], seconds: 0).give()
        }
        XCTAssertEqual(code, 0)
    }
}
