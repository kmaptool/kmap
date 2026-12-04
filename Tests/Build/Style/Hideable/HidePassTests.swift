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

    func testNothingChosenHidesNothing() throws {
        XCTAssertEqual(try hide([], in: neighbour, "points"), neighbour)
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}
