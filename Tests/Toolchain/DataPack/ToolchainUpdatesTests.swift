import XCTest

@testable import kmap

final class ToolchainUpdatesTests: XCTestCase {
    func testEveryBuildAsksEveryTimeAndNeverAsksNever() {
        let now = Date()
        XCTAssertFalse(
            ToolchainUpdates.everyBuild.stillGood(checked: now, now: now),
            "asked again even a second later"
        )
        XCTAssertTrue(
            ToolchainUpdates.never.stillGood(checked: nil, now: now),
            "never asked at all, so any answer still stands"
        )
    }

    func testAnIntervalHoldsUntilItHasPassed() {
        let now = Date()
        let cadence = ToolchainUpdates.monthly
        XCTAssertTrue(
            cadence.stillGood(
                checked: now.addingTimeInterval(-29 * 24 * 3600),
                now: now
            )
        )
        XCTAssertFalse(
            cadence.stillGood(
                checked: now.addingTimeInterval(-31 * 24 * 3600),
                now: now
            )
        )
        XCTAssertFalse(cadence.stillGood(checked: nil, now: now))
        XCTAssertFalse(cadence.stillGood(checked: now.addingTimeInterval(.day), now: now), "of a wrong clock")
    }

    func testTheIntervalsAreTheOnesTheSettingOffers() {
        let day = 24.0 * 3600
        XCTAssertEqual(
            ToolchainUpdates.allCases.map(\.interval),
            [0, 7 * day, 30 * day, 182 * day, 365 * day, nil]
        )
        XCTAssertEqual(
            ToolchainUpdates.allCases.map(\.rawValue),
            ["everyBuild", "weekly", "monthly", "halfYear", "year", "never"]
        )
    }

    func testTheStoredSettingSurvivesAWriteAndReadsBackAsItself() throws {
        var settings = Settings.default
        XCTAssertEqual(settings.toolchainUpdates, .monthly, "the shipped cadence")
        settings.toolchainUpdates = .halfYear
        settings.dataChecked["sea"] = Date(timeIntervalSince1970: 1_000_000)
        let data = try JSONEncoder().encode(settings)
        let back = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(back.toolchainUpdates, .halfYear)
        XCTAssertEqual(back.dataChecked["sea"], Date(timeIntervalSince1970: 1_000_000))
    }

    func testAFileFromBeforeTheSettingReadsAsTheDefault() throws {
        let older = Data(#"{"outputDirectory":"/tmp","maxNodesPerTile":1200000}"#.utf8)
        let read = try XCTUnwrap(SettingsDecoder.decode(older)).settings
        XCTAssertEqual(read.toolchainUpdates, .monthly)
        XCTAssertTrue(read.dataChecked.isEmpty)
    }
}
