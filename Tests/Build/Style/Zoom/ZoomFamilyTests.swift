import XCTest

@testable import kmap

final class ZoomFamilyTests: XCTestCase {
    /// Rules left out, by their condition: the repair marker of kmap is a diagnostic, and the land
    /// and the sea are under every zoom.
    private static let notOffered = ["kmap:repair="] + ZoomFamily.groundLayers

    func testEveryRuleInTheStyleBelongsToAFamily() throws {
        let directory = try RealBaseStyle.preparedDirectory()

        var orphans: [String] = []
        var counted = 0
        for file in Set(ZoomFamily.all.flatMap(\.files)).sorted() {
            guard
                let text = try? String(
                    contentsOf: directory.appendingPathComponent(file),
                    encoding: .utf8
                )
            else { continue }
            for rule in ZoomRuleScan.rules(in: text.components(separatedBy: "\n"))
            where ZoomRuleScan.resolution(in: rule.type) != nil {
                counted += 1
                if ZoomFamily.all.contains(where: { $0.claims(rule.condition, in: file) }) {
                    continue
                }
                let condition = rule.condition.trimmingCharacters(in: .whitespaces)
                guard !Self.notOffered.contains(where: condition.contains) else { continue }
                orphans.append("\(file): \(condition.prefix(90))")
            }
        }
        XCTAssertGreaterThan(counted, 150, "the style should have rules in it to check")
        XCTAssertEqual(orphans, [], "rules no family claims, so nobody can move them")
    }
}
