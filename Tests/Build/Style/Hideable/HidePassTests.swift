import XCTest

@testable import kmap

final class HidePassTests: RuleTestCase {
    private let neighbour = "stock:neighbour=yes [0x01 resolution 24]"

    private func hide(_ ids: Set<String>, in text: String, _ file: String) throws -> String {
        try files.write(text, to: file)
        try HidePass(hidden: ids).apply(to: files, log: log)
        return try read(file)
    }

    func testAHiddenFeatureLosesItsTypeAndNothingElseChanges() throws {
        let feature = try XCTUnwrap(HideableFeatures.all.first { $0.substitutions.count == 1 })
        let rule = feature.substitutions[0]
        XCTAssertEqual(
            try hide([feature.id], in: "\(neighbour)\n\(rule.old)\n", rule.file),
            "\(neighbour)\n\(rule.new)\n"
        )
        XCTAssertEqual(log.snapshot().map(\.text), ["hidden: \(feature.name)"])
    }

    func testARuleThatHasMovedAndAFeatureNobodyKnowsAreNamed() throws {
        let feature = try XCTUnwrap(HideableFeatures.all.first { !$0.substitutions.isEmpty })
        XCTAssertEqual(try hide([feature.id, "no-such-feature"], in: neighbour, "points"), neighbour)
        XCTAssertEqual(warnings.count, 2)
        XCTAssertTrue(warnings.contains { $0.contains(feature.name) })
        XCTAssertTrue(warnings.contains { $0.contains("no-such-feature") })
    }

    /// Or a pump on a well would be "Well (not drinkable)".
    func testTheNotesOfAHiddenKindGoWithIt() throws {
        let well = try XCTUnwrap(HideableFeatures.feature(id: "man_made-water_well"))
        let note = "man_made=water_well & drinking_water=no & name!=* { name 'Note' }"
        let others = "man_made=water_tap & name!=* { name 'Tap' }\nman_made=water_well & a=b { set c=d }"
        let text = try hide([well.id], in: "\(note)\n\(others)\n\(well.substitutions[0].old)", "points")
        XCTAssertEqual(text, "\(others)\n\(well.substitutions[0].new)")
    }

    func testNothingChosenHidesNothing() throws {
        XCTAssertEqual(try hide([], in: neighbour, "points"), neighbour)
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}
