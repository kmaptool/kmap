import XCTest

@testable import kmap

final class ZoomSurveyTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-survey-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func surveyed() throws -> (ZoomSurvey, ZoomFamily, far: Int) {
        let rungs = ZoomRungs(levels: LevelsProfile.smooth.levels)
        let family = try XCTUnwrap(
            ZoomFamily.all.first { $0.claims("highway=path", in: "lines") },
            "no family claims a path"
        )
        let far = rungs.bits[2]
        try FileTools.write(
            """
            highway=path [0x16 resolution \(rungs.bits[0])]
            highway=path & bicycle=yes [0x16 resolution \(far)]
            """,
            to: directory.appendingPathComponent("lines")
        )
        return (ZoomSurvey(styleAt: directory, levels: .smooth), family, far)
    }

    func testTheRecordIsWrittenWithSortedKeys() throws {
        _ = try surveyed()
        ZoomSurvey.record(directory)
        let data = try Data(contentsOf: directory.appendingPathComponent(ZoomSurvey.measuredFile))
        let spreads = try JSONDecoder().decode([String: [String: ZoomSpread]].self, from: data)
        XCTAssertFalse(spreads.values.allSatisfy(\.isEmpty), "the path family was recorded")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(data, try encoder.encode(spreads))
    }

    func testAStyleWithoutRulesSurveysAsEmpty() {
        let survey = ZoomSurvey(styleAt: directory, levels: .smooth)
        XCTAssertTrue(survey.isEmpty)
        XCTAssertNil(survey.spread(ZoomFamily.all[0]))
    }

    func testAFamilySpreadsFromItsFinestRuleToItsCoarsest() throws {
        let (survey, family, _) = try surveyed()
        XCTAssertFalse(survey.isEmpty)
        let spread = try XCTUnwrap(survey.spread(family))
        XCTAssertEqual(spread.finest, 0)
        XCTAssertEqual(spread.coarsest, 2)
        XCTAssertEqual(spread.rules, 2)
    }
}
