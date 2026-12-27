import XCTest

@testable import kmap

final class VocabularyPassTests: RuleTestCase {
    private func codes(_ text: String) -> Set<Int> {
        Set(text.allMatches("\\[0x[0-9a-f]+").compactMap { Int($0.dropFirst(3), radix: 16) })
    }

    func testEveryStockRuleIsMovedAndEveryLayerAdded() throws {
        for file in RuleFiles.drawing {
            let stock = RenumberedRule.all.filter { $0.file == file }
            let rules = try run(VocabularyPass(), on: stock.map(\.old).joined(separator: "\n"), in: file)
            for rule in stock { XCTAssertTrue(rules.contains(rule.new), rule.name) }
            for layer in AddedLayer.all where layer.file == file {
                XCTAssertTrue(rules.contains(layer.text), layer.name)
                XCTAssertTrue(layer.text.contains(layer.marker), layer.name)
            }
        }
    }

    /// A palette made before would lose the meaning.
    func testEveryNewNumberHasTheOldOneToGoBackTo() {
        for rule in RenumberedRule.all {
            let kind = MapElementKind.allCases.first { $0.ruleFile == rule.file }
            let old = codes(rule.old)
            for code in codes(rule.new).subtracting(old) {
                let number = WidenedNumber.all.first { $0.kind == kind && $0.now == code }
                XCTAssertNotNil(number, "\(rule.name): \(TypeMeaning.hex(code))")
                if !old.isEmpty { XCTAssertTrue(number?.was.map(old.contains) == true, rule.name) }
            }
        }
        for layer in AddedLayer.all {
            for code in codes(layer.text) {
                XCTAssertTrue(WidenedNumber.all.contains { $0.now == code && $0.was == nil }, layer.name)
            }
        }
    }

    /// It may be the outline of a school or a quarry too.
    func testABarrierDoesNotEndTheWay() throws {
        let stock = try XCTUnwrap(RenumberedRule.all.first { $0.name == "hedge" }).old
        let text = try run(CliffPass(), on: try run(VocabularyPass(), on: stock, in: "lines"), in: "lines")
        let rules = TypeRuleReader.rules(in: text)
            .filter { $0.condition.contains("barrier=") || $0.condition.contains("natural=cliff") }
        XCTAssertEqual(rules.count, 4)
        for rule in rules { XCTAssertTrue(rule.changesACopy, rule.raw) }
    }

    func testALiftAndAGradeGoBackToTheNumberTheySharedWithTheirKind() {
        func was(_ code: Int) -> Int? { WidenedNumber.all.first { $0.kind == .line && $0.now == code }?.was }
        XCTAssertEqual(was(0x38), 0x25, "a cable car is a lift")
        for grade in FerrataRules.grades { XCTAssertEqual(was(grade.code), FerrataRules.plainCode) }
    }

    func testNoNumberIsGivenTwice() {
        for kind in MapElementKind.allCases {
            let numbers = WidenedNumber.all.filter { $0.kind == kind }.map(\.now)
            XCTAssertEqual(numbers.count, Set(numbers).count)
        }
    }
}
